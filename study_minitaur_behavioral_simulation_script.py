# ==============================================================================
# STUDY BEHAVIORAL SIMULATION (GOOGLE COLAB / PYTHON)
# Model: marcelbinz/Llama-3.1-Minitaur-8B-adapter
# Design: 2-Group Between-Subjects (Known 20 min vs. Unknown Open-Ended, N = 120)
# ==============================================================================

# Install dependencies if running in a fresh Google Colab runtime:
# !pip install -q transformers accelerate bitsandbytes peft torch pandas numpy

import re
import random
import numpy as np
import pandas as pd
import torch
from transformers import AutoTokenizer, AutoModelForCausalLM, BitsAndBytesConfig
from peft import PeftModel

# 1. Reproducibility Seed
SEED = 202
random.seed(SEED)
np.random.seed(SEED)
torch.manual_seed(SEED)
if torch.cuda.is_available():
    torch.cuda.manual_seed_all(SEED)

# 2. Load Base Model & Minitaur-8B Behavioral Adapter
BASE_MODEL = "unsloth/Meta-Llama-3.1-8B-bnb-4bit"
ADAPTER_MODEL = "marcelbinz/Llama-3.1-Minitaur-8B-adapter"

bnb_config = BitsAndBytesConfig(
    load_in_4bit=True,
    bnb_4bit_quant_type="nf4",
    bnb_4bit_compute_dtype=torch.float16,
    bnb_4bit_use_double_quant=True,
)

tokenizer = AutoTokenizer.from_pretrained(ADAPTER_MODEL)
if tokenizer.pad_token is None:
    tokenizer.pad_token = tokenizer.eos_token

base_model = AutoModelForCausalLM.from_pretrained(
    BASE_MODEL,
    quantization_config=bnb_config,
    device_map="auto",
)
model = PeftModel.from_pretrained(base_model, ADAPTER_MODEL)
model.eval()

# 3. Helper Functions for BFI-2 Sampling and Behavioral Anchors
def clip_normal(mean, sd, size):
    vals = np.random.normal(loc=mean, scale=sd, size=size)
    return np.round(np.clip(vals, 1.00, 5.00), 2)

def describe_trait(trait, score):
    descriptions = {
        "openness": (
            "low (prefers routine, conventional, and predictable tasks)",
            "moderate (balanced between routine and openness to new or unstructured situations)",
            "high (curious, adaptable, comfortable with novel and open-ended situations)",
        ),
        "conscientiousness": (
            "low (spontaneous, flexible with schedules, less concerned with strict structure)",
            "moderate (reasonably organized while adaptable to unexpected requests)",
            "high (highly organized, dutiful, reliable, and attentive to responsibilities)",
        ),
        "extraversion": (
            "low (reserved, quiet, prefers independent activities)",
            "moderate (moderately sociable and comfortable in peer interactions)",
            "high (outgoing, energetic, and socially engaged with peers)",
        ),
        "agreeableness": (
            "low (skeptical, prioritizes own boundaries and self-interest over compliance)",
            "moderate (generally cooperative while maintaining reasonable personal limits)",
            "high (compassionate, accommodating, eager to maintain harmony and help others)",
        ),
        "neuroticism": (
            "low (emotionally stable, calm, rarely worries or feels social anxiety)",
            "moderate (experiences typical day-to-day stress without excessive anxiety)",
            "high (anxious, easily stressed, sensitive to uncertainty and interpersonal evaluation)",
        ),
    }
    low_d, mod_d, high_d = descriptions[trait]
    if score < 2.75:
        return low_d
    elif score <= 3.75:
        return mod_d
    return high_d

def build_prompt(row):
    if row["condition"] == "known":
        scenario_text = (
            "A fellow student in your class asks if you can stay after class to help "
            "them organize their study materials. They tell you that helping them will "
            "take exactly 20 minutes."
        )
        question_text = (
            "On a scale from 1 (Extremely Unwilling) to 7 (Extremely Willing), how willing "
            "are you to spend 20 minutes helping this student organize study materials?"
        )
    else:
        scenario_text = (
            "A fellow student in your class asks if you can stay after class to help "
            "them organize their study materials. They tell you they have no idea how "
            "long it will take—it is completely open-ended and could take anywhere from "
            "15 minutes to well over an hour."
        )
        question_text = (
            "On a scale from 1 (Extremely Unwilling) to 7 (Extremely Willing), how willing "
            "are you to commit an uncertain, open-ended amount of time helping this "
            "student organize study materials?"
        )

    return (
        f"You are a {row['age']}-year-old {row['gender']} undergraduate student attending "
        f"New York University.\n"
        f"Your personality profile on the Big Five Inventory-2 (1 to 5 scale) is:\n"
        f"- Open-Mindedness: {row['openness']:.2f} ({describe_trait('openness', row['openness'])})\n"
        f"- Conscientiousness: {row['conscientiousness']:.2f} ({describe_trait('conscientiousness', row['conscientiousness'])})\n"
        f"- Extraversion: {row['extraversion']:.2f} ({describe_trait('extraversion', row['extraversion'])})\n"
        f"- Agreeableness: {row['agreeableness']:.2f} ({describe_trait('agreeableness', row['agreeableness'])})\n"
        f"- Negative Emotionality (Neuroticism): {row['neuroticism']:.2f} ({describe_trait('neuroticism', row['neuroticism'])})\n\n"
        f"Scenario:\n{scenario_text}\n\n"
        f"Question:\n{question_text}\n"
        f"Respond ONLY with your chosen number inside double angle brackets like <<5>>.\n"
        f"Your answer: <<"
    )

# 4. Generate Stratified Participant Sample (N = 120; 30M/30F per Condition)
n_per_cell = 30
cells = [
    ("known", "Male"),
    ("known", "Female"),
    ("unknown", "Male"),
    ("unknown", "Female"),
]

records = []
pid = 1
for cond, gen in cells:
    for _ in range(n_per_cell):
        records.append({
            "participant_id": pid,
            "condition": cond,
            "gender": gen,
            "age": int(np.random.randint(18, 23)),
        })
        pid += 1

df = pd.DataFrame(records)
df = df.sample(frac=1.0, random_state=SEED).reset_index(drop=True)
df["participant_id"] = np.arange(1, len(df) + 1)

N = len(df)
df["openness"] = clip_normal(3.70, 0.60, N)
df["conscientiousness"] = clip_normal(3.45, 0.65, N)
df["extraversion"] = clip_normal(3.25, 0.70, N)
df["agreeableness"] = clip_normal(3.65, 0.60, N)
df["neuroticism"] = clip_normal(3.05, 0.75, N)

# 5. Run Behavioral Inference
responses_raw = []
ratings = []

for _, row in df.iterrows():
    prompt = build_prompt(row)
    inputs = tokenizer(prompt, return_tensors="pt").to(model.device)
    with torch.no_grad():
        outputs = model.generate(
            **inputs,
            max_new_tokens=4,
            do_sample=True,
            temperature=0.8,
            pad_token_id=tokenizer.eos_token_id,
        )
    generated = tokenizer.decode(outputs[0][inputs["input_ids"].shape[1]:], skip_special_tokens=True)
    responses_raw.append(generated.strip())
    match = re.search(r"([1-7])", generated)
    ratings.append(int(match.group(1)) if match else np.nan)

df["raw_response"] = responses_raw
df["willingness_to_help"] = ratings

# 6. Export Dataset
output_filename = "nyu_willingness_to_help_study.csv"
df.to_csv(output_filename, index=False)
print(f"Saved {output_filename} with {df['willingness_to_help'].notna().sum()}/{len(df)} valid responses.")