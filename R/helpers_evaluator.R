# =============================================================================
# helpers_evaluator.R  — data preparation and LMM shared by the rater-group analyses
#
# Not run directly; loaded with source() by these two scripts:
#   - fig_scores_by_evaluator.R  (S Figure 3)
#   - results_numbers.R          (numbers reported in the Results)
#
# Required packages (install once):
#   install.packages(c("lme4", "lmerTest"))
# =============================================================================


# ---- 1. Rating-level data ---------------------------------------------------
# One row = one rating (the score one rater gave to one response)
#   Human: 3 professors + 10 students × 105 responses = 1,365 rows
#   Judge: 105 responses = 105 rows (treated as one rater)
build_ratings <- function(human, judge) {
  hum <- data.frame(evaluator = human$evaluator,
                    group     = human$role,          # "professor" / "student"
                    qid       = human$qid,
                    model     = human$model,
                    score     = human$mean_score)
  jdg <- data.frame(evaluator = "Judge",
                    group     = "judge",
                    qid       = judge$qid,
                    model     = judge$model,
                    score     = judge$mean_score)
  out <- rbind(hum, jdg)
  out$score <- round(out$score, 10)   # remove tiny floating-point differences
  if (!all(out$group %in% c("professor", "student", "judge"))) {
    stop("The role column has values other than professor / student: ",
         paste(unique(human$role), collapse = ", "))
  }
  out
}

# x-axis labels (number of raters counted from the data)
evaluator_group_labels <- function(ratings) {
  n_prof <- length(unique(ratings$evaluator[ratings$group == "professor"]))
  n_stud <- length(unique(ratings$evaluator[ratings$group == "student"]))
  c(professor = paste0("Professors\n(n = ", n_prof, ")"),
    student   = paste0("Students\n(n = ", n_stud, ")"),
    judge     = "LLM\nJudge")
}

# x-axis labels with italic n (plotmath), in the order professor, student, judge
# atop = two lines, displaystyle = keep normal text size
evaluator_group_axis_labels <- function(ratings) {
  n_prof <- length(unique(ratings$evaluator[ratings$group == "professor"]))
  n_stud <- length(unique(ratings$evaluator[ratings$group == "student"]))
  c(as.expression(bquote(atop(displaystyle("Professors"), displaystyle("(" * italic(n) == .(n_prof) * ")")))),
    as.expression(bquote(atop(displaystyle("Students"),   displaystyle("(" * italic(n) == .(n_stud) * ")")))),
    expression(atop(displaystyle("LLM"), displaystyle("Judge"))))
}

# P value label for figures (drawn with parse = TRUE): italic P, number kept to 3 decimals
fmt_p_math <- function(p) {
  ifelse(p < .001, 'italic(P) < "0.001"',
         paste0('italic(P) == "', formatC(p, format = "f", digits = 3), '"'))
}


# ---- 2. LMM: rater-group effect within each model ---------------------------
# score ~ rater group + (1 | rater) + (1 | item)
#   - rater as a random effect, so the unit of the group comparison is the rater
#   - item (qid) as a random effect: scores on the same item are correlated
#   - test of the group effect: F test with Satterthwaite degrees of freedom (lmerTest)
#   - reference group = professors; student and judge coefficients = difference from professors
fit_evaluator_lmm <- function(ratings, models = MODEL_ORDER) {
  if (!requireNamespace("lmerTest", quietly = TRUE)) {
    stop('The lmerTest package is required. Run install.packages(c("lme4", "lmerTest")) in the Console')
  }
  do.call(rbind, lapply(models, function(m) {
    d <- ratings[ratings$model == m, ]
    d$group <- factor(d$group, levels = c("professor", "student", "judge"))
    fit <- lmerTest::lmer(score ~ group + (1 | evaluator) + (1 | qid),
                          data = d, REML = TRUE)
    a  <- anova(fit)                         # overall test of the group effect
    co <- summary(fit)$coefficients
    data.frame(
      model     = m,
      F         = a[["F value"]][1],
      df_num    = a[["NumDF"]][1],
      df_den    = a[["DenDF"]][1],
      p_group   = a[["Pr(>F)"]][1],
      b_student = co["groupstudent", "Estimate"],
      p_student = co["groupstudent", "Pr(>|t|)"],
      b_judge   = co["groupjudge", "Estimate"],
      p_judge   = co["groupjudge", "Pr(>|t|)"],
      singular  = lme4::isSingular(fit)      # TRUE: a random-effect variance is near 0 (interpret with care)
    )
  }))
}

# P values in manuscript format: P < 0.001 / P = 0.074 (with leading zero)
fmt_p <- function(p) {
  ifelse(p < .001, "P < 0.001",
         paste0("P = ", formatC(p, format = "f", digits = 3)))
}

# Mean per rater (for checking)
rater_means <- function(ratings) {
  aggregate(score ~ model + group + evaluator, data = ratings, FUN = mean)
}

# Print LMM results to the Console (for captions and text)
print_lmm <- function(lmm) {
  cat("\n== LMM: score ~ rater group + (1|rater) + (1|item), by model ==\n")
  print(data.frame(
    model       = lmm$model,
    group_F     = sprintf("F(%.0f, %.1f) = %.2f", lmm$df_num, lmm$df_den, lmm$F),
    group_P     = fmt_p(lmm$p_group),
    student_vs_prof = sprintf("%+.2f (%s)", lmm$b_student, fmt_p(lmm$p_student)),
    judge_vs_prof   = sprintf("%+.2f (%s)", lmm$b_judge,   fmt_p(lmm$p_judge)),
    singular    = lmm$singular
  ), row.names = FALSE)
}
