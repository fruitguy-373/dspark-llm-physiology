# =============================================================================
# fig_evaluator_agreement.R  — model scores by rater group (A) + rank correlation and agreement between rater groups (B) (Figure 3)
#
#   A. Mean model score for professors / students / LLM Judge (grouped bars, y axis 1–5)
#   B. Spearman rho and ICC(2,1) for professor–student, professor–judge, student–judge (grouped bars, 0–1)
#   → the two panels are combined top (A) and bottom (B), with 95% CI error bars in B
#     (item-level bootstrap)  → output/(format)/evaluator_agreement_ci
#
# Data (data/ folder):
#   - tidy_human_eval.csv  : individual human ratings (13 raters × 105 responses = 1,365 rows; not public)
#       columns used: evaluator, role (professor/student), qid, model, mean_score
#   - llm_judge_tidy.csv   : LLM Judge ratings (105 responses)
#       columns used: qid, model, mean_score
#
# Calculation:
#   A: mean of all scores (mean_score) in each group
#   B: for each of the 105 responses, the mean of the 3 professors, the mean of the 10 students,
#      and the judge score; then Spearman rank correlation and ICC(2,1) (two-way random effects,
#      absolute agreement, single measure) for each pair of groups
#
# Packages: ggplot2, patchwork (install once: install.packages("patchwork"))
# =============================================================================

source("R/00_setup.R")
library(patchwork)


# ---- 1. Read data -----------------------------------------------------------
human <- read.csv("data/tidy_human_eval.csv",
                  check.names = FALSE, fileEncoding = "UTF-8-BOM")
judge <- read.csv("data/llm_judge_tidy.csv",
                  check.names = FALSE, fileEncoding = "UTF-8-BOM")

# Number of raters counted from the data (n = 3, n = 10 in the labels)
n_prof    <- length(unique(human$evaluator[human$role == "professor"]))
n_student <- length(unique(human$evaluator[human$role == "student"]))

GROUP_LABELS <- c(
  professor = paste0("Professors (n = ", n_prof, ")"),
  student   = paste0("Students (n = ", n_student, ")"),
  judge     = "LLM Judge"
)
# x-axis labels with italic n (plotmath). GROUP_LABELS above is still used for order and Console tables
GROUP_AXIS_LABELS <- c(
  as.expression(bquote("Professors (" * italic(n) == .(n_prof) * ")")),
  as.expression(bquote("Students (" * italic(n) == .(n_student) * ")")),
  expression("LLM Judge")
)


# ---- 2. Panel A data: mean by group × model -------------------------------
grp_human <- aggregate(mean_score ~ role + model, data = human, FUN = mean)
grp_judge <- aggregate(mean_score ~ model, data = judge, FUN = mean)
grp_judge$role <- "judge"

grp <- rbind(grp_human, grp_judge[, c("role", "model", "mean_score")])
grp$group <- factor(GROUP_LABELS[grp$role], levels = GROUP_LABELS)
grp$model <- factor(grp$model, levels = MODEL_ORDER)

if (any(is.na(grp$group)) || any(is.na(grp$model))) {
  stop("Unexpected role or model values. role: ",
       paste(unique(human$role), collapse = ", "))
}


# ---- 3. Panel B data: group means per response → agreement ----------------
# response = item (qid) × model → 105
ans_human <- aggregate(mean_score ~ qid + model + role, data = human, FUN = mean)
ans <- merge(
  merge(setNames(ans_human[ans_human$role == "professor", c("qid", "model", "mean_score")],
                 c("qid", "model", "professor")),
        setNames(ans_human[ans_human$role == "student", c("qid", "model", "mean_score")],
                 c("qid", "model", "student")),
        by = c("qid", "model")),
  setNames(judge[, c("qid", "model", "mean_score")], c("qid", "model", "judge")),
  by = c("qid", "model")
)
if (nrow(ans) != 105) warning("Number of responses is not 105: ", nrow(ans))

# Round to 10 decimal places: tiny floating-point differences in the means
# (e.g., 4.333333333333333 vs 4.333333333333334) would treat equal scores as different
# and change the handling of ties in Spearman ranks; rounding restores the ties
for (v in c("professor", "student", "judge")) ans[[v]] <- round(ans[[v]], 10)

# ICC(2,1): two-way random effects, absolute agreement, single measure (Shrout & Fleiss / McGraw & Wong)
icc_2_1 <- function(x) {
  x  <- as.matrix(x); n <- nrow(x); k <- ncol(x)
  gm <- mean(x); rm <- rowMeans(x); cm <- colMeans(x)
  msr <- k * sum((rm - gm)^2) / (n - 1)                       # between responses
  msc <- n * sum((cm - gm)^2) / (k - 1)                       # between raters
  res <- x - outer(rm, rep(1, k)) - outer(rep(1, n), cm) + gm
  mse <- sum(res^2) / ((n - 1) * (k - 1))                     # residual
  (msr - mse) / (msr + (k - 1) * mse + k * (msc - mse) / n)
}

PAIRS <- list(
  c("professor", "student", "Professor\u2013Student"),   # \u2013 = en dash
  c("professor", "judge",   "Professor\u2013Judge"),
  c("student",   "judge",   "Student\u2013Judge")
)

agr <- do.call(rbind, lapply(PAIRS, function(p) {
  a <- ans[[p[1]]]; b <- ans[[p[2]]]
  data.frame(pair   = p[3],
             metric = names(METRIC_COLORS),
             value  = c(cor(a, b, method = "spearman"),
                        icc_2_1(cbind(a, b))))
}))
agr$pair   <- factor(agr$pair, levels = sapply(PAIRS, `[`, 3))
agr$metric <- factor(agr$metric, levels = names(METRIC_COLORS))

# 95% CI: item-level bootstrap (the three model responses to an item are resampled together)
boot_idx <- boot_cluster_indices(ans$qid)
agr$lo <- NA_real_; agr$hi <- NA_real_
for (p in PAIRS) {
  a <- ans[[p[1]]]; b <- ans[[p[2]]]
  rho_b <- sapply(boot_idx, function(i) cor(a[i], b[i], method = "spearman"))
  icc_b <- sapply(boot_idx, function(i) icc_2_1(cbind(a[i], b[i])))
  r_rho <- agr$pair == p[3] & agr$metric == names(METRIC_COLORS)[1]
  r_icc <- agr$pair == p[3] & agr$metric == names(METRIC_COLORS)[2]
  agr[r_rho, c("lo", "hi")] <- as.list(ci95(rho_b))
  agr[r_icc, c("lo", "hi")] <- as.list(ci95(icc_b))
}


# ---- 4. Panel A -------------------------------------------------------------
# 1–5 scale, so bars start at 1 (same approach as the domain bar chart)
n_models <- length(MODEL_ORDER)
step_a   <- BAR_DODGE / n_models
half_a   <- (BAR_WIDTH / n_models) / 2
grp$x    <- as.numeric(grp$group) + (as.numeric(grp$model) - (n_models + 1) / 2) * step_a

fig_a <- ggplot(grp) +
  geom_rect(aes(xmin = x - half_a, xmax = x + half_a,
                ymin = 1, ymax = mean_score, fill = model),
            alpha = BAR_ALPHA) +
  (if (SHOW_BAR_LABELS)
    geom_text(aes(x = x, y = mean_score, label = sprintf("%.2f", mean_score)),
              vjust = -0.5, size = BAR_LABEL_SIZE, family = FONT_FAMILY)
   else NULL) +
  scale_fill_manual(values = MODEL_COLORS) +
  scale_x_continuous(breaks = seq_along(GROUP_LABELS), labels = GROUP_AXIS_LABELS) +
  scale_y_continuous(breaks = 1:5) +
  coord_cartesian(xlim = c(0.5, length(GROUP_LABELS) + 0.5),
                  ylim = c(1, 5.3), expand = FALSE) +
  labs(x = NULL, y = "Mean Score (1\u20135)", fill = NULL) +
  theme_paper() +
  theme(legend.position = "top")


# ---- 5. Panel B -------------------------------------------------------------
# Grouped by coefficient (Spearman rho / ICC), with the three rater pairs side by side in each group
#   → pairs are compared within a coefficient (rho and ICC measure different things and are not compared directly)
# Bar width is the same as in panel A (three bars per group)
METRIC_AXIS_LABELS <- c(
  "Spearman \u03c1" = "Spearman \u03c1\n(rank correlation)",
  "ICC(2,1)"        = "ICC(2,1)\n(absolute agreement)"
)
agr$pair <- factor(agr$pair, levels = names(PAIR_COLORS))

panel_b <- function(with_ci) {
  pd <- position_dodge(width = BAR_DODGE)
  ggplot(agr, aes(x = metric, y = value, fill = pair)) +
    geom_col(position = pd, width = BAR_WIDTH, alpha = BAR_ALPHA) +
    (if (with_ci)
      geom_errorbar(aes(ymin = lo, ymax = hi), position = pd,
                    width = ERRORBAR_WIDTH, linewidth = ERRORBAR_LINE)
     else NULL) +
    (if (SHOW_BAR_LABELS)
      geom_text(aes(y = if (with_ci) hi else value, label = sprintf("%.2f", value)),
                position = pd, vjust = -0.5, size = BAR_LABEL_SIZE, family = FONT_FAMILY)
     else NULL) +
    scale_fill_manual(values = PAIR_COLORS) +
    scale_x_discrete(labels = METRIC_AXIS_LABELS) +
    scale_y_continuous(limits = c(0, if (with_ci) 1.1 else 1.0),
                       breaks = seq(0, 1, by = 0.2), expand = c(0, 0)) +
    labs(x = NULL,
         y = if (with_ci) "Coefficient (95% CI)" else "Coefficient",
         fill = NULL) +
    theme_paper() +
    theme(legend.position = "top")
}

fig_b_ci <- panel_b(with_ci = TRUE)    # with 95% CIs (Figure 3)


# ---- 6. Combine (A top, B bottom) ------------------------------------------
COMBINED_HEIGHTS <- c(1.1, 1)   # A : B height ratio
COMBINED_SIZE    <- c(7, 6)     # width, height (inches)

combine_ab <- function(top, bottom) {
  # No overall title for the combined figure (described in the caption)
  # Legends are right-aligned on the same line as the A, B tags to save space at the top
  (top / bottom) +
    plot_layout(heights = COMBINED_HEIGHTS) +
    plot_annotation(tag_levels = "A") &
    theme(legend.justification = "right",
          plot.tag = element_text(face = "bold", size = BASE_SIZE + 3,
                                  family = FONT_FAMILY, hjust = 0, vjust = 1))
}

fig_eval_ci <- combine_ab(fig_a, fig_b_ci)

print(fig_eval_ci)
save_figure(fig_eval_ci, "evaluator_agreement_ci",
            width = COMBINED_SIZE[1], height = COMBINED_SIZE[2])


# ---- 7. Tables printed to the Console ---------------------------------------
cat("\n== A. Mean model score by rater group ==\n")
print(round(xtabs(mean_score ~ group + model, data = grp), 2))
cat("\n== B. Agreement between rater groups (", nrow(ans), " responses) ==\n", sep = "")
print(round(xtabs(value ~ pair + metric, data = agr), 3))
cat("\n== B. 95% CI (item-level bootstrap, ", BOOT_N, " resamples) \u2014 for text and caption ==\n", sep = "")
print(data.frame(pair = agr$pair, metric = agr$metric,
                 value = round(agr$value, 3),
                 CI = sprintf("%.2f\u2013%.2f", agr$lo, agr$hi)), row.names = FALSE)
