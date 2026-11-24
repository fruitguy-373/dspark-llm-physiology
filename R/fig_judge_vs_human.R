# =============================================================================
# fig_judge_vs_human.R  — score difference between the LLM Judge and human raters by domain (S Figure 4)
#
# y axis: 6 rating domains + Overall,  x axis: judge − human score difference
# Two points per domain: vs professors and vs students
# point = mean difference over the 105 responses, horizontal line = 95% CI (item-level bootstrap)
# left of 0 = judge stricter, right of 0 = judge more lenient
#   → output/(format)/judge_vs_human_by_domain
#
# Data (data/ folder):
#   - tidy_human_eval.csv : columns role, qid, model, 6 domain scores (1.–6.), mean_score (not public)
#   - llm_judge_tidy.csv  : columns qid, model, 6 domain scores (1.–6.), mean_score
# Domain columns are found by their leading number (1–6).
# =============================================================================

source("R/00_setup.R")


# ---- 1. Read data -----------------------------------------------------------
human <- read.csv("data/tidy_human_eval.csv",
                  check.names = FALSE, fileEncoding = "UTF-8-BOM")
judge <- read.csv("data/llm_judge_tidy.csv",
                  check.names = FALSE, fileEncoding = "UTF-8-BOM")

# Domain number → actual column name
find_domain_cols <- function(df) {
  cols <- sapply(names(DOMAIN_LABELS), function(no) {
    hit <- grep(paste0("^", no, "\\."), names(df), value = TRUE)
    if (length(hit) != 1) stop("Column for domain ", no, " not found.")
    hit
  })
  c(cols, Overall = "mean_score")
}
cols_h <- find_domain_cols(human)
cols_j <- find_domain_cols(judge)
ROW_LABELS <- c(DOMAIN_LABELS, Overall = "Overall")   # top-to-bottom order


# ---- 2. Scores per response (item × model) --------------------------------
# Mean of the 3 professors and mean of the 10 students for each response
answer_means <- function(r) {
  d <- human[human$role == r, ]
  out <- aggregate(d[, cols_h], by = list(qid = d$qid, model = d$model), FUN = mean)
  names(out)[-(1:2)] <- ROW_LABELS
  out
}
prof <- answer_means("professor")
stud <- answer_means("student")
jdg  <- judge[, c("qid", "model", cols_j)]
names(jdg)[-(1:2)] <- ROW_LABELS

# Align rows by response
key <- paste(jdg$qid, jdg$model)
prof <- prof[match(key, paste(prof$qid, prof$model)), ]
stud <- stud[match(key, paste(stud$qid, stud$model)), ]
if (anyNA(prof$qid) || anyNA(stud$qid)) stop("Responses in the judge and human ratings do not match.")
if (nrow(jdg) != 105) warning("Number of responses is not 105: ", nrow(jdg))


# ---- 3. Differences, 95% CIs, Wilcoxon test (Console only) -----------------
boot_idx <- boot_cluster_indices(jdg$qid)   # item-level bootstrap

res <- do.call(rbind, lapply(names(HUMAN_GROUP_COLORS), function(g) {
  base <- if (g == "vs Professors") prof else stud
  do.call(rbind, lapply(ROW_LABELS, function(r) {
    # Rounding: prevents tiny floating-point errors from turning zero differences into non-zero ones (Wilcoxon ties and zeros)
    d  <- round(jdg[[r]] - base[[r]], 10)
    ci <- ci95(sapply(boot_idx, function(i) mean(d[i])))
    data.frame(row = r, group = g, diff = mean(d), lo = ci[1], hi = ci[2],
               p_wilcoxon = suppressWarnings(wilcox.test(d, exact = FALSE)$p.value))
  }))
}))

# Vertical position: Accuracy at the top, Overall at the bottom. Professor points shifted up, student points down
n_rows   <- length(ROW_LABELS)
DODGE_Y  <- 0.15
res$y    <- (n_rows + 1 - match(res$row, ROW_LABELS)) +
            ifelse(res$group == "vs Professors", DODGE_Y, -DODGE_Y)
res$group <- factor(res$group, levels = names(HUMAN_GROUP_COLORS))


# ---- 4. Figure --------------------------------------------------------------
x_lim <- range(c(res$lo, res$hi, 0)) + c(-0.15, 0.15)   # automatic range + margin

title_text <- if (SHOW_TITLE) "Score Difference Between LLM Judge and Human Raters by Domain" else NULL

fig_jh <- ggplot(res) +
  geom_vline(xintercept = 0, color = "grey40", linewidth = 0.5) +
  geom_hline(yintercept = 1.5, color = "grey75", linetype = "dotted") +  # separates Overall
  geom_linerange(aes(xmin = lo, xmax = hi, y = y, color = group),
                 linewidth = 0.8) +
  geom_point(aes(x = diff, y = y, fill = group, shape = group),
             size = 3, color = "black", stroke = 0.4) +
  # Direction labels
  annotate("text", x = 0, y = n_rows + 0.75, label = "\u2190 Judge stricter   ",
           hjust = 1, size = BAR_LABEL_SIZE, family = FONT_FAMILY, color = "grey30") +
  annotate("text", x = 0, y = n_rows + 0.75, label = "   Judge more lenient \u2192",
           hjust = 0, size = BAR_LABEL_SIZE, family = FONT_FAMILY, color = "grey30") +
  scale_fill_manual(values = HUMAN_GROUP_COLORS, name = NULL) +
  scale_color_manual(values = HUMAN_GROUP_COLORS, name = NULL) +
  scale_shape_manual(values = HUMAN_GROUP_SHAPES, name = NULL) +
  scale_y_continuous(breaks = n_rows:1, labels = ROW_LABELS) +
  coord_cartesian(xlim = x_lim, ylim = c(0.5, n_rows + 1)) +
  labs(title = title_text,
       x = "Score Difference (Judge \u2212 Human)",
       y = NULL) +
  theme_paper() +
  theme(
    legend.position    = "top",
    panel.grid.major.y = element_blank(),
    panel.grid.major.x = element_line(color = "grey80", linetype = "dashed",
                                      linewidth = 0.3)
  )

print(fig_jh)
save_figure(fig_jh, "judge_vs_human_by_domain", width = 7, height = 4.5)


# ---- 5. Table printed to the Console (for text and captions) ---------------
cat("\n== Judge \u2212 Human score difference (", nrow(jdg), " responses, 95% CI: item-level bootstrap, ",
    BOOT_N, " resamples, P: Wilcoxon signed-rank) ==\n", sep = "")
print(data.frame(row   = res$row,
                 group = res$group,
                 diff  = sprintf("%+.2f", res$diff),
                 CI    = sprintf("%+.2f to %+.2f", res$lo, res$hi),
                 P     = signif(res$p_wilcoxon, 2)),
      row.names = FALSE)
