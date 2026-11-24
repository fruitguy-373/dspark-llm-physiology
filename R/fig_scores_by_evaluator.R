# =============================================================================
# fig_scores_by_evaluator.R  — score distribution by rater group for each model (S Figure 3)
#
# Three panels (one per model) × three rater groups (professors / students / LLM Judge)
# Box plots + small points (one point = one rating: 105 professor, 350 student, 35 judge ratings per model)
# Each panel shows the P value of the rater-group effect from the LMM
#   → output/(format)/scores_by_evaluator_group
#
# Data: data/tidy_human_eval.csv (not public), data/llm_judge_tidy.csv
# Packages: ggplot2, lme4, lmerTest
# =============================================================================

source("R/00_setup.R")
source("R/helpers_evaluator.R")


# ---- 1. Data + LMM ----------------------------------------------------------
human <- read.csv("data/tidy_human_eval.csv", check.names = FALSE, fileEncoding = "UTF-8-BOM")
judge <- read.csv("data/llm_judge_tidy.csv",  check.names = FALSE, fileEncoding = "UTF-8-BOM")

ratings <- build_ratings(human, judge)
GROUP_LABELS <- evaluator_group_labels(ratings)
lmm <- fit_evaluator_lmm(ratings)

ratings$group <- factor(ratings$group, levels = names(GROUP_LABELS))
ratings$model <- factor(ratings$model, levels = MODEL_ORDER)
lmm$model     <- factor(lmm$model, levels = MODEL_ORDER)


# ---- 2. Settings for this figure --------------------------------------------
EV_POINT_SIZE    <- 0.3     # rating points (very small)
EV_POINT_ALPHA   <- 0.15    # very light: many points (350 student ratings per model) form a background
SHOW_RATING_POINTS <- TRUE # show small points (one rating each). FALSE shows boxes only
EV_BOX_WIDTH    <- 0.6
SHOW_LMM_P      <- TRUE    # show "Group effect: P = ..." at the top of each panel
EV_SIZE         <- c(7, 4) # figure width, height (inches)


# ---- 3. Figure --------------------------------------------------------------
title_text <- if (SHOW_TITLE) "Score Distribution by Evaluator Group" else NULL

fig_ev <- ggplot(ratings, aes(x = group, y = score)) +
  geom_boxplot(aes(fill = model), width = EV_BOX_WIDTH, alpha = BOX_ALPHA,
               color = BOX_LINE_COLOR, outlier.shape = NA) +
  (if (SHOW_RATING_POINTS)
    geom_point(color = POINT_COLOR, size = EV_POINT_SIZE, alpha = EV_POINT_ALPHA,
               position = position_jitter(width = 0.15, height = 0.03, seed = JITTER_SEED))
   else NULL) +
  (if (SHOW_LMM_P)
    geom_text(data = lmm, aes(x = 2, y = 5.35, label = paste0('"Group effect: " * ', fmt_p_math(p_group))),
              inherit.aes = FALSE, parse = TRUE, size = BAR_LABEL_SIZE * 0.9, family = FONT_FAMILY)
   else NULL) +
  facet_wrap(~ model, nrow = 1) +
  scale_fill_manual(values = MODEL_COLORS, guide = "none") +
  scale_x_discrete(labels = evaluator_group_axis_labels(ratings)) +
  scale_y_continuous(breaks = 1:5) +
  coord_cartesian(ylim = c(1, if (SHOW_LMM_P) 5.5 else 5.1)) +
  labs(title = title_text, x = NULL, y = "Mean Score (1–5)") +
  theme_paper() +
  theme(strip.background = element_rect(fill = "grey95", color = NA),
        strip.text       = element_text(face = "bold", size = BASE_SIZE),
        axis.text.x      = element_text(size = BASE_SIZE - 2),
        panel.spacing    = unit(0.8, "lines"))

print(fig_ev)
save_figure(fig_ev, "scores_by_evaluator_group", width = EV_SIZE[1], height = EV_SIZE[2])


# ---- 4. Tables printed to the Console (for text and captions) ---------------
print_lmm(lmm)

cat("\n== Median [IQR] by rater group (rating level) ==\n")
print(aggregate(score ~ model + group, data = ratings, FUN = function(v)
  sprintf("%.2f [%.2f–%.2f]", median(v), quantile(v, .25), quantile(v, .75))),
  row.names = FALSE)
