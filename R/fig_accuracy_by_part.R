# =============================================================================
# fig_accuracy_by_part.R  — multiple-choice accuracy by organ system (S Figure 1)
#
# Grouped bar chart: 5 organ systems × 3 models, with accuracy (%) above each bar.
#   → output/accuracy_by_part.(pdf/tiff/png)
#
# Data (data/ folder):
#   - mcq_accuracy_by_part.csv
#     columns: part, Claude Sonnet 4.5, GPT-4o, Gemini 3.1 Pro  (values in %)
#     rows: Gastrointestinal, Cardiovascular, Respiratory, Renal, Endocrine, Overall
#
# 5 multiple-choice questions per organ system × 10 repeated runs = 50 responses per model.
# Repeated runs are clustered within items, so simple confidence intervals would be too
# narrow; no error bars are drawn.
# =============================================================================

source("R/00_setup.R")


# ---- 1. Read data -----------------------------------------------------------
acc_raw <- read.csv("data/mcq_accuracy_by_part.csv",
                    check.names = FALSE, fileEncoding = "UTF-8-BOM")

# Drop the "Overall" row: keep only the organ systems listed in PART_LABELS (00_setup.R)
acc_raw <- acc_raw[acc_raw$part %in% names(PART_LABELS), ]

# Check that all 5 organ systems were read
if (nrow(acc_raw) != length(PART_LABELS)) {
  stop("Organ system names do not match PART_LABELS. Organ systems read: ",
       paste(acc_raw$part, collapse = ", "))
}

# Wide table (organ system × model columns) → long table (one row = one organ system × one model)
acc <- do.call(rbind, lapply(MODEL_ORDER, function(m) {
  if (!m %in% names(acc_raw)) stop("Model column not found in the CSV: ", m)
  data.frame(part = acc_raw$part, model = m, accuracy = acc_raw[[m]])
}))

# Organ system labels and order, model order
acc$part  <- factor(PART_LABELS[acc$part], levels = PART_LABELS)
acc$model <- factor(acc$model, levels = MODEL_ORDER)


# ---- 2. Figure --------------------------------------------------------------
title_text <- if (SHOW_TITLE) "Multiple-Choice Accuracy by Organ System" else NULL

fig_acc <- ggplot(acc, aes(x = part, y = accuracy, fill = model)) +
  geom_col(position = position_dodge(width = BAR_DODGE),
           width = BAR_WIDTH, alpha = BAR_ALPHA) +
  # Values above bars (100.0 → "100", 76.0 → "76"); toggled with SHOW_BAR_LABELS in 00_setup.R
  (if (SHOW_BAR_LABELS)
    geom_text(aes(label = sprintf("%g", accuracy)),
              position = position_dodge(width = BAR_DODGE),
              vjust = -0.5, size = BAR_LABEL_SIZE, family = FONT_FAMILY)
   else NULL) +
  scale_fill_manual(values = MODEL_COLORS) +
  # Room up to 108 so labels above 100 are not cut off; ticks only up to 100
  scale_y_continuous(limits = c(0, 108), breaks = seq(0, 100, by = 20),
                     expand = c(0, 0)) +
  labs(title = title_text,
       x = "Organ System",
       y = "Accuracy (%)",
       fill = NULL) +
  theme_paper() +
  theme(legend.position = "top")   # horizontal legend above the plot (does not cover the bars)

print(fig_acc)   # preview in the RStudio Plots pane
save_figure(fig_acc, "accuracy_by_part")


# ---- 3. Table printed to the Console ----------------------------------------
cat("\n== Accuracy by organ system (%) ==\n")
print(xtabs(accuracy ~ part + model, data = acc))
