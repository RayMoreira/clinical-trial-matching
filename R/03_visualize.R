# ============================================================================
# 03_visualize.R
# ----------------------------------------------------------------------------
# Builds charts from the cohort reports using ggplot2. Covers the
# "visualization methods" side of the role. In production these same outputs
# (the result tables / CSVs) would feed a Tableau or Power BI dashboard.
#
# Usage:  Rscript R/03_visualize.R   (run 01 and 02 first)
# ============================================================================

# install.packages("ggplot2")
suppressPackageStartupMessages(library(ggplot2))

dir.create("output/figures", showWarnings = FALSE)

# --- Chart 1: hypertension prevalence by age band --------------------------
prev <- read.csv("output/report_03_htn_prevalence_by_age.csv")

p1 <- ggplot(prev, aes(x = age_band, y = pct_prevalence)) +
  geom_col(fill = "#2c7fb8") +
  geom_text(aes(label = paste0(pct_prevalence, "%")), vjust = -0.4, size = 3.5) +
  labs(title = "Hypertension prevalence by age band",
       subtitle = "Synthea synthetic cohort (n = 140)",
       x = "Age band", y = "Prevalence (%)") +
  theme_minimal(base_size = 12)

ggsave("output/figures/htn_prevalence.png", p1, width = 7, height = 4.5, dpi = 120)

# --- Chart 2: top 10 diagnoses ---------------------------------------------
diag <- read.csv("output/report_02_top_diagnoses.csv")
diag <- head(diag[order(-diag$n_patients), ], 10)
diag$condition <- factor(diag$condition, levels = rev(diag$condition))

p2 <- ggplot(diag, aes(x = condition, y = n_patients)) +
  geom_col(fill = "#31a354") +
  coord_flip() +
  labs(title = "Top 10 active diagnoses in the cohort",
       x = NULL, y = "Number of patients") +
  theme_minimal(base_size = 12)

ggsave("output/figures/top_diagnoses.png", p2, width = 7, height = 4.5, dpi = 120)

# --- Chart 3: monthly encounter trend --------------------------------------
enc <- read.csv("output/report_04_monthly_encounters.csv")
# year_month comes in as 'YYYY-MM' text; append a day so it parses to a Date.
enc$year_month <- as.Date(paste0(enc$year_month, "-01"), format = "%Y-%m-%d")
enc <- enc[!is.na(enc$year_month), ]

p3 <- ggplot(enc, aes(x = year_month, y = n_encounters)) +
  geom_line(color = "#de2d26", linewidth = 0.9) +
  geom_point(color = "#de2d26", size = 1.6) +
  labs(title = "Monthly clinical encounter volume",
       x = NULL, y = "Encounters") +
  theme_minimal(base_size = 12)

ggsave("output/figures/monthly_encounters.png", p3, width = 7, height = 4.5, dpi = 120)

message("Figures saved to output/figures/.")
