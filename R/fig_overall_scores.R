# =============================================================================
# fig_overall_scores.R  — overall score distribution by model: humans (13 pooled) vs LLM judge (S Figure 2)
#
# Two groups on the x axis (Human / LLM Judge), each with three model box plots + item points (35)
# one point = one response (human: mean of the 13 raters, judge: judge score)
# Significance brackets for the three model pairs in each group (Wilcoxon signed-rank, paired by item, Bonferroni)
#   → output/(format)/overall_scores_human_judge
#
# Data (data/ folder):
#   - tidy_human_eval.csv : columns qid, model, mean_score (not public)
#   - llm_judge_tidy.csv  : columns qid, model, mean_score
# =============================================================================

source("R/00_setup.R")


# ---- 1. Read data -----------------------------------------------------------
human <- read.csv("data/tidy_human_eval.csv",
                  check.names = FALSE, fileEncoding = "UTF-8-BOM")
judge <- read.csv("data/llm_judge_tidy.csv",
                  check.names = FALSE, fileEncoding = "UTF-8-BOM")

n_raters <- length(unique(human$evaluator))
RATER_LABELS <- c(human = paste0("Human (pooled, n = ", n_raters, ")"),
                  judge = "LLM Judge")
# x-axis labels with italic n (plotmath). RATER_LABELS is still used for order and Console tables
RATER_AXIS_LABELS <- c(as.expression(bquote("Human (pooled, " * italic(n) == .(n_raters) * ")")),
                       expression("LLM Judge"))

# Human: mean of the 13 raters per response (item × model)
# Rounded to 10 decimal places so tiny floating-point errors do not break ties (Wilcoxon ranks)
hum <- aggregate(mean_score ~ qid + model, data = human, FUN = mean)
hum$score <- round(hum$mean_score, 10)
hum$rater <- "human"

jdg <- data.frame(qid = judge$qid, model = judge$model,
                  score = round(judge$mean_score, 10), rater = "judge")

scores <- rbind(hum[, c("qid", "model", "score", "rater")], jdg)
scores$rater <- factor(scores$rater, levels = names(RATER_LABELS))
scores$model <- factor(scores$model, levels = MODEL_ORDER)
if (anyNA(scores$model)) stop("Model names do not match MODEL_ORDER.")


# ---- 2. Horizontal positions -----------------------------------------------
# Three model boxes side by side within each group (Human = 1, Judge = 2)
n_models  <- length(MODEL_ORDER)
BOX_STEP  <- 0.30                     # distance between box centers within a group
BOX_W     <- 0.25                     # box width
model_offset <- function(m) (as.numeric(m) - (n_models + 1) / 2) * BOX_STEP
scores$x  <- as.numeric(scores$rater) + model_offset(scores$model)
scores$box_id <- interaction(scores$rater, scores$model)


# ---- 3. Significance tests (three model pairs in each group) --------------
PAIRS <- list(c(1, 2), c(2, 3), c(1, 3))   # positions in MODEL_ORDER
stars <- function(p) ifelse(p < .001, "***", ifelse(p < .01, "**",
                       ifelse(p < .05, "*", "ns")))

sig <- do.call(rbind, lapply(names(RATER_LABELS), function(r) {
  d <- scores[scores$rater == r, ]
  w <- reshape(d[, c("qid", "model", "score")], idvar = "qid",
               timevar = "model", direction = "wide")
  do.call(rbind, lapply(PAIRS, function(pr) {
    a <- w[[paste0("score.", MODEL_ORDER[pr[1]])]]
    b <- w[[paste0("score.", MODEL_ORDER[pr[2]])]]
    p <- suppressWarnings(wilcox.test(a, b, paired = TRUE, exact = FALSE)$p.value)
    data.frame(rater = r, m1 = pr[1], m2 = pr[2], p = p,
               p_bonf = min(1, p * length(PAIRS)))
  }))
}))
sig$label <- stars(sig$p_bonf)

# Bracket positions: adjacent pairs on the lower row, the outer pair (1–3) on the upper row
BRACKET_Y   <- c(5.1, 5.3)     # heights of the lower and upper rows
BRACKET_TIP <- 0.05            # length of the downward ticks at both ends
BRACKET_GAP <- 0.02            # small gap so adjacent brackets do not touch
sig$level <- ifelse(sig$m2 - sig$m1 == 1, 1, 2)
sig$y     <- BRACKET_Y[sig$level]
base_x    <- match(sig$rater, names(RATER_LABELS))
sig$x1    <- base_x + (sig$m1 - (n_models + 1) / 2) * BOX_STEP + BRACKET_GAP
sig$x2    <- base_x + (sig$m2 - (n_models + 1) / 2) * BOX_STEP - BRACKET_GAP

brackets <- rbind(
  data.frame(x = sig$x1, xend = sig$x2, y = sig$y, yend = sig$y),               # horizontal line
  data.frame(x = sig$x1, xend = sig$x1, y = sig$y, yend = sig$y - BRACKET_TIP), # left end
  data.frame(x = sig$x2, xend = sig$x2, y = sig$y, yend = sig$y - BRACKET_TIP)  # right end
)


# ---- 4. Figure --------------------------------------------------------------
# Settings for this figure
Y_MIN        <- 1.5    # y-axis start (below the lowest point, 1.67). Box plots need not start at 1
Y_BREAKS     <- seq(1.5, 5, by = 0.5)
OVERALL_POINT_SIZE  <- 1.0   # point size (smaller than the shared POINT_SIZE)
OVERALL_POINT_ALPHA <- 0.8   # slightly darker because the points are smaller
OVERALL_SIZE <- c(7, 5.5)    # figure width, height (inches)

y_top <- if (SHOW_SIG_BRACKETS) 5.45 else 5.1
if (min(scores$score) < Y_MIN) warning("Some scores are below Y_MIN \u2192 lower Y_MIN.")
title_text <- if (SHOW_TITLE) "Overall Scores by Model: Human Raters vs LLM Judge" else NULL

fig_overall <- ggplot(scores, aes(x = x, y = score)) +
  geom_boxplot(aes(group = box_id, fill = model),
               width = BOX_W, alpha = BOX_ALPHA, color = BOX_LINE_COLOR,
               outlier.shape = NA) +
  geom_point(color = POINT_COLOR, size = OVERALL_POINT_SIZE, alpha = OVERALL_POINT_ALPHA,
             position = position_jitter(width = 0.05, height = 0, seed = JITTER_SEED)) +
  (if (SHOW_SIG_BRACKETS) list(
    geom_segment(data = brackets, aes(x = x, xend = xend, y = y, yend = yend),
                 inherit.aes = FALSE, linewidth = 0.4),
    geom_text(data = sig, aes(x = (x1 + x2) / 2, y = y, label = label),
              inherit.aes = FALSE, vjust = -0.2, size = BAR_LABEL_SIZE,
              family = FONT_FAMILY)
  ) else NULL) +
  scale_fill_manual(values = MODEL_COLORS) +
  scale_x_continuous(breaks = seq_along(RATER_LABELS), labels = RATER_AXIS_LABELS) +
  scale_y_continuous(breaks = Y_BREAKS) +
  coord_cartesian(xlim = c(0.5, length(RATER_LABELS) + 0.5),
                  ylim = c(Y_MIN, y_top), expand = FALSE) +
  labs(title = title_text, x = NULL, y = "Mean Score (1\u20135)", fill = NULL) +
  theme_paper() +
  theme(legend.position = "top")

print(fig_overall)
save_figure(fig_overall, "overall_scores_human_judge",
            width = OVERALL_SIZE[1], height = OVERALL_SIZE[2])


# ---- 5. Tables printed to the Console (for text and captions) --------------
cat("\n== Median [IQR] by model (35 responses) ==\n")
summ <- aggregate(score ~ rater + model, data = scores, FUN = function(v)
  sprintf("%.2f [%.2f\u2013%.2f]", median(v), quantile(v, .25), quantile(v, .75)))
summ$rater <- RATER_LABELS[as.character(summ$rater)]
print(summ, row.names = FALSE)

cat("\n== Wilcoxon signed-rank (paired by item), Bonferroni correction ==\n")
print(data.frame(rater  = RATER_LABELS[sig$rater],
                 pair   = paste(MODEL_ORDER[sig$m1], "vs", MODEL_ORDER[sig$m2]),
                 P      = signif(sig$p, 2),
                 P_bonf = signif(sig$p_bonf, 2),
                 label  = sig$label),
      row.names = FALSE)
