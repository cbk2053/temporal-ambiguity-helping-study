# ==============================================================================
# Willingness to Help — Complete Statistical Analysis & Visualization
# Dataset: nyu_willingness_to_help.csv
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Load Required Packages
# ------------------------------------------------------------------------------
library(tidyverse)
library(interactions)
library(effectsize)

# ------------------------------------------------------------------------------
# 2. Load and Clean Data
# ------------------------------------------------------------------------------
# Select "nyu_willingness_to_help.csv" when the file picker opens
df <- read.csv(file.choose()) %>%
  filter(!is.na(willingness_to_help)) %>%
  mutate(
    condition = factor(condition, levels = c("known", "unknown")),
    gender = factor(gender),
    # Mean-center all 5 OCEAN traits so main effects and interactions are cleanly interpretable
    openness_c = scale(openness, center = TRUE, scale = FALSE)[, 1],
    conscientiousness_c = scale(conscientiousness, center = TRUE, scale = FALSE)[, 1],
    extraversion_c = scale(extraversion, center = TRUE, scale = FALSE)[, 1],
    agreeableness_c = scale(agreeableness, center = TRUE, scale = FALSE)[, 1],
    neuroticism_c = scale(neuroticism, center = TRUE, scale = FALSE)[, 1]
  )

# ------------------------------------------------------------------------------
# 3. Descriptive Statistics (Table 1)
# ------------------------------------------------------------------------------
cat("\n=== 1A. DESCRIPTIVE STATISTICS BY CONDITION ===\n")
desc_by_condition <- df %>%
  group_by(condition) %>%
  summarise(
    n = n(),
    mean_willingness = mean(willingness_to_help),
    sd_willingness = sd(willingness_to_help),
    median_willingness = median(willingness_to_help),
    iqr_willingness = IQR(willingness_to_help),
    .groups = "drop"
  )
print(desc_by_condition)

cat("\n=== 1B. OVERALL SAMPLE DESCRIPTIVES (AGE, OCEAN TRAITS, OUTCOME) ===\n")
desc_overall <- df %>%
  summarise(
    across(
      c(age, openness, conscientiousness, extraversion, agreeableness, neuroticism, willingness_to_help),
      list(M = mean, SD = sd)
    )
  )
print(desc_overall)

# ------------------------------------------------------------------------------
# 4. Baseline Main-Effect Comparison: Welch's t-test & Cohen's d
# ------------------------------------------------------------------------------
cat("\n=== 2. INDEPENDENT SAMPLES T-TEST & COHEN'S D ===\n")
print(t.test(willingness_to_help ~ condition, data = df, var.equal = FALSE))
print(cohens_d(willingness_to_help ~ condition, data = df))

# ------------------------------------------------------------------------------
# 5. Hierarchical Multiple Linear Regression
# ------------------------------------------------------------------------------
# Model 1: Main Effects Only (Condition + 5 OCEAN traits + Age + Gender)
model_main <- lm(
  willingness_to_help ~ condition + openness_c + conscientiousness_c +
    extraversion_c + agreeableness_c + neuroticism_c + age + gender,
  data = df
)

# Model 2: Full Interaction Model (Adds all 5 OCEAN x Condition moderation terms)
model_interactions <- lm(
  willingness_to_help ~ condition * (openness_c + conscientiousness_c +
                                       extraversion_c + agreeableness_c + neuroticism_c) +
    age + gender,
  data = df
)

cat("\n=== 3. MULTIPLE REGRESSION: MODEL 1 (MAIN EFFECTS) ===\n")
print(summary(model_main))

cat("\n=== 4. MULTIPLE REGRESSION: MODEL 2 (OCEAN x CONDITION INTERACTIONS) ===\n")
print(summary(model_interactions))

cat("\n=== 5. MODEL COMPARISON (DO INTERACTIONS IMPROVE FIT / DELTA R^2?) ===\n")
print(anova(model_main, model_interactions))

# ------------------------------------------------------------------------------
# 6. 95% Confidence Intervals & Standardized Betas (APA Tables)
# ------------------------------------------------------------------------------
cat("\n=== 6A. MODEL 1: 95% CONFIDENCE INTERVALS & STANDARDIZED BETAS ===\n")
print(confint(model_main))
print(standardize_parameters(model_main))

cat("\n=== 6B. MODEL 2: 95% CONFIDENCE INTERVALS & STANDARDIZED BETAS ===\n")
print(confint(model_interactions))
print(standardize_parameters(model_interactions))

# ------------------------------------------------------------------------------
# 7. OLS Regression Assumption Checks & Diagnostics (Model 2)
# ------------------------------------------------------------------------------
cat("\n=== 7. OLS ASSUMPTION CHECKS & DIAGNOSTICS (MODEL 2) ===\n")

# Normality of residuals
cat("\n--- Shapiro-Wilk Normality Test on Model 2 Residuals ---\n")
print(shapiro.test(residuals(model_interactions)))

# Influential observations
cat("\n--- Max Cook's Distance ---\n")
print(max(cooks.distance(model_interactions)))

# Homoscedasticity / Non-constant variance check (base R Breusch-Pagan auxiliary regression)
res_sq <- residuals(model_interactions)^2
bp_aux <- lm(res_sq ~ fitted(model_interactions))
cat("\n--- Homoscedasticity Check (Residuals^2 ~ Fitted) ---\n")
print(summary(bp_aux)$coefficients)

# Multicollinearity check (Manual VIF calculation; no extra package required)
X <- model.matrix(model_interactions)[, -1]
vifs <- sapply(seq_len(ncol(X)), function(i) {
  1 / (1 - summary(lm(X[, i] ~ X[, -i]))$r.squared)
})
names(vifs) <- colnames(X)
cat("\n--- Variance Inflation Factors (VIFs) for Model 2 ---\n")
print(round(vifs, 2))

# ------------------------------------------------------------------------------
# 8. Post-Hoc Simple Slopes Analysis
# ------------------------------------------------------------------------------
cat("\n=== 8A. SIMPLE SLOPES: OPENNESS ===\n")
print(sim_slopes(model_interactions, pred = openness_c, modx = condition,
                 confint = TRUE, johnson_neyman = FALSE))

cat("\n=== 8B. SIMPLE SLOPES: AGREEABLENESS ===\n")
print(sim_slopes(model_interactions, pred = agreeableness_c, modx = condition,
                 confint = TRUE, johnson_neyman = FALSE))

cat("\n=== 8C. SIMPLE SLOPES: NEUROTICISM ===\n")
print(sim_slopes(model_interactions, pred = neuroticism_c, modx = condition,
                 confint = TRUE, johnson_neyman = FALSE))

cat("\n=== 8D. SIMPLE SLOPES: CONSCIENTIOUSNESS ===\n")
print(sim_slopes(model_interactions, pred = conscientiousness_c, modx = condition,
                 confint = TRUE, johnson_neyman = FALSE))

# ------------------------------------------------------------------------------
# 9. Interaction Visualizations
# ------------------------------------------------------------------------------
# Plot 1: Openness x Condition
p_openness <- interact_plot(
  model_interactions,
  pred = openness_c,
  modx = condition,
  interval = TRUE,
  x.label = "Open-Mindedness (Mean-Centered)",
  y.label = "Willingness to Help (1-7 Scale)",
  legend.main = "Time Condition"
) +
  theme_minimal(base_size = 13)
print(p_openness)

# Plot 2: Agreeableness x Condition
p_agreeableness <- interact_plot(
  model_interactions,
  pred = agreeableness_c,
  modx = condition,
  interval = TRUE,
  x.label = "Agreeableness (Mean-Centered)",
  y.label = "Willingness to Help (1-7 Scale)",
  legend.main = "Time Condition"
) +
  theme_minimal(base_size = 13)
print(p_agreeableness)

# Plot 3: Neuroticism x Condition
p_neuroticism <- interact_plot(
  model_interactions,
  pred = neuroticism_c,
  modx = condition,
  interval = TRUE,
  x.label = "Negative Emotionality / Neuroticism (Mean-Centered)",
  y.label = "Willingness to Help (1-7 Scale)",
  legend.main = "Time Condition"
) +
  theme_minimal(base_size = 13)
print(p_neuroticism)

# Plot 4: Conscientiousness x Condition
p_conscientiousness <- interact_plot(
  model_interactions,
  pred = conscientiousness_c,
  modx = condition,
  interval = TRUE,
  x.label = "Conscientiousness (Mean-Centered)",
  y.label = "Willingness to Help (1-7 Scale)",
  legend.main = "Time Condition"
) +
  theme_minimal(base_size = 13)
print(p_conscientiousness)

# ------------------------------------------------------------------------------
# 10. Software & Package Versions (Transparency & Reproducibility)
# ------------------------------------------------------------------------------
cat("\n=== 9. SOFTWARE & PACKAGE VERSIONS ===\n")
cat("R:", R.version.string, "\n")
for (pkg in c("tidyverse", "ggplot2", "interactions", "effectsize")) {
  cat(pkg, ":", as.character(packageVersion(pkg)), "\n")
}
