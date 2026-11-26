# =============================================================================
# fig_reproducibility.R  — reproducibility of repeated responses (S Figure 5)
#
# Mean cosine similarity among the 10 repeated responses to each item,
# shown as box plots by model + item points (35).
#   → output/reproducibility_bge_m3.(pdf/tiff/png)
#
# Data (data/ folder):
#   - bge_m3_reproducibility.csv  (Question ID, Model, Run Count, Mean Similarity, Std Dev)
# =============================================================================

source("R/00_setup.R")


# ---- 1. Read data -----------------------------------------------------------
# Columns are renamed to qid, model, similarity.

bge_raw <- read.csv("data/bge_m3_reproducibility.csv",
                    check.names = FALSE, fileEncoding = "UTF-8-BOM")
bge <- data.frame(
  qid        = bge_raw[["Question ID"]],
  model      = bge_raw[["Model"]],
  similarity = bge_raw[["Mean Similarity"]]
)


# ---- 2. Plot function -------------------------------------------------------
#   method_label : method name shown in the title
#   y_range      : y-axis range c(lower, upper)
#   y_step       : y-axis tick interval

plot_reproducibility <- function(df, method_label, y_range, y_step) {

  # Fixed model order (MODEL_ORDER in 00_setup.R)
  df$model <- factor(df$model, levels = MODEL_ORDER)

  # Check 1: model names that differ from MODEL_ORDER become NA
  if (any(is.na(df$model))) {
    stop("Some model names do not match MODEL_ORDER. Check 00_setup.R.")
  }

  # Check 2: warn about points outside the y-axis range (they would be cut off)
  outside <- df[df$similarity < y_range[1] | df$similarity > y_range[2], ]
  if (nrow(outside) > 0) {
    warning(method_label, ": ", nrow(outside), " points outside the y-axis range \u2192 widen y_range.\n",
            paste(outside$qid, outside$model, round(outside$similarity, 4),
                  collapse = "\n"))
  }

  title_text <- if (SHOW_TITLE) {
    paste0("Response Reproducibility Across 10 Repeated Runs (", method_label, ")")
  } else {
    NULL
  }

  ggplot(df, aes(x = model, y = similarity)) +
    # Box plot without outlier points (the item points below would draw them twice)
    geom_boxplot(aes(fill = model),
                 width = BOX_WIDTH, alpha = BOX_ALPHA,
                 color = BOX_LINE_COLOR, outlier.shape = NA) +
    # 35 item points
    geom_point(color = POINT_COLOR, size = POINT_SIZE, alpha = POINT_ALPHA,
               position = position_jitter(width = JITTER_WIDTH, height = 0,
                                          seed = JITTER_SEED)) +
    scale_fill_manual(values = MODEL_COLORS) +
    # coord_cartesian zooms the view only (unlike scale limits it does not drop data,
    #                  so all points are used for the box plot)
    coord_cartesian(ylim = y_range) +
    scale_y_continuous(breaks = seq(y_range[1], y_range[2], by = y_step)) +
    labs(title = title_text,
         x = NULL,
         y = "Mean Cosine Similarity") +
    theme_paper()
}


# ---- 3. Draw and save -------------------------------------------------------
# BGE: values 0.89–0.98 → axis 0.88–1.00 (starting at 0.90 would cut off two GPT-4o points)
fig_bge <- plot_reproducibility(bge, "BGE-M3",
                                y_range = c(0.88, 1.00), y_step = 0.02)

print(fig_bge)     # preview in the RStudio Plots pane

save_figure(fig_bge, "reproducibility_bge_m3")


# ---- 4. Summary table printed to the Console --------------------------------
summarise_by_model <- function(df, label) {
  df$model <- factor(df$model, levels = MODEL_ORDER)
  out <- do.call(rbind, lapply(split(df$similarity, df$model), function(v) {
    c(n = length(v), mean = mean(v), median = median(v), min = min(v), max = max(v))
  }))
  cat("\n==", label, "==\n")
  print(round(out, 4))
}
summarise_by_model(bge, "BGE-M3")
