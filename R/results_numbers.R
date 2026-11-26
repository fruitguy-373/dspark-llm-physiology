# =============================================================================
# results_numbers.R  — computes every number reported in the Results and saves them as tables
#
# Draws no figures; computes all numbers in the order of the Results subsections.
#   1. Model performance     : mean (SD), LMM model effect, post hoc comparisons, d_z, item type, accuracy, GEE
#   2. By rating domain      : domain × model mean (SD), domain-wise LMM
#   3. Between rater groups  : group mean (SD), group-effect LMM, within-group ICC, between-group rho and ICC (95% CI)
#   4. Judge − human         : score difference by domain, 95% CI, Wilcoxon P
#   5. Response reproducibility: BGE-M3 similarity median [IQR]
#
# Output (output/tables/, saved with a UTF-8 BOM so Excel opens them correctly):
#   - results_numbers.csv     : all numbers (section / item / target / value / 95% CI / P / method / text)
#   - table_model_summary.csv : summary by model (S Table 5)
#   - domain_lmm_posthoc.csv  : domain-wise post hoc comparisons
#   - Console                 : numbers by section in a format ready to copy into the text
#
# Data (data/): tidy_human_eval.csv (not public), llm_judge_tidy.csv,
#               mcq_graded_750.csv, bge_m3_reproducibility.csv
# Packages: ggplot2, lme4, lmerTest, geepack
#   install once: install.packages("geepack")
#
# Same calculation rules as the figure scripts:
#   - means per response are rounded to 10 decimal places (ties in Spearman and Wilcoxon)
#   - 95% CIs from an item-level bootstrap (BOOT_N resamples, seed BOOT_SEED; 00_setup.R)
#   - ICC(2,1): two-way random effects, absolute agreement, single measure
# =============================================================================

source("R/00_setup.R")
source("R/helpers_evaluator.R")
if (!requireNamespace("geepack", quietly = TRUE)) {
  stop('The geepack package is required. Run install.packages("geepack") in the Console')
}


# ---- 0. Read data -----------------------------------------------------------
rd <- function(f) read.csv(file.path("data", f), check.names = FALSE, fileEncoding = "UTF-8-BOM")
human <- rd("tidy_human_eval.csv")
judge <- rd("llm_judge_tidy.csv")
mcq   <- rd("mcq_graded_750.csv")
bge   <- rd("bge_m3_reproducibility.csv")

QTYPE_MCQ <- "multiple-choice"
QTYPE_SA  <- "short-answer"
REF_MODEL <- "GPT-4o"                                  # reference model (for ORs and coefficients)
LEVELS_REF <- c(REF_MODEL, setdiff(MODEL_ORDER, REF_MODEL))

# correct column of mcq_graded_750.csv (True/False text or logical) → 0/1
mcq$correct <- as.integer(as.logical(mcq$correct))


# ---- Helpers for collecting results -----------------------------------------
OUT <- list()
add <- function(section, item, target, value, lo = NA, hi = NA, p = NA,
                method = "", text = "") {
  OUT[[length(OUT) + 1]] <<- data.frame(
    section = section, item = item, target = target,
    value = value, ci_low = lo, ci_high = hi, p = p,
    method = method, text = text, stringsAsFactors = FALSE)
}
f2  <- function(x) sprintf("%.2f", x)
f3  <- function(x) sprintf("%.3f", x)
msd <- function(v) sprintf("%.2f (%.2f)", mean(v), sd(v))
ci_txt <- function(lo, hi, d = 2) sprintf(paste0("%.", d, "f–%.", d, "f"), lo, hi)

# Save a CSV with a UTF-8 BOM so that Excel reads special characters correctly
write_csv_bom <- function(df, path) {
  tmp <- tempfile(fileext = ".csv")
  write.csv(df, tmp, row.names = FALSE, fileEncoding = "UTF-8")   # save as UTF-8 first
  body <- readBin(tmp, "raw", file.info(tmp)$size)
  writeBin(c(as.raw(c(0xEF, 0xBB, 0xBF)), body), path)           # then prepend the 3-byte BOM
  unlink(tmp)
}

# ICC(2,1) and ICC(2,k): rows = responses, columns = raters (or rater groups)
icc2 <- function(x) {
  x  <- as.matrix(x); n <- nrow(x); k <- ncol(x)
  gm <- mean(x); rm <- rowMeans(x); cm <- colMeans(x)
  msr <- k * sum((rm - gm)^2) / (n - 1)
  msc <- n * sum((cm - gm)^2) / (k - 1)
  res <- x - outer(rm, rep(1, k)) - outer(rep(1, n), cm) + gm
  mse <- sum(res^2) / ((n - 1) * (k - 1))
  c(single  = (msr - mse) / (msr + (k - 1) * mse + k * (msc - mse) / n),
    average = (msr - mse) / (msr + (msc - mse) / n))
}


# =============================================================================
# 1. Model performance
# =============================================================================
S1 <- "1. Model performance"
human$model_ref <- factor(human$model, levels = LEVELS_REF)

# 1-1. Mean (SD) by model: 1,365 ratings
for (m in MODEL_ORDER) {
  v <- human$mean_score[human$model == m]
  add(S1, "Human rating mean (SD)", m, mean(v), method = "rating level", text = msd(v))
}

# 1-2. LMM: score ~ model + (1|item) + (1|rater), Wald chi-square for the model effect
fit_m <- lmerTest::lmer(mean_score ~ model_ref + (1 | qid) + (1 | evaluator),
                        data = human, REML = TRUE)
b <- lme4::fixef(fit_m)[-1]
V <- as.matrix(vcov(fit_m))[-1, -1]
wald <- as.numeric(t(b) %*% solve(V) %*% b)
p_wald <- pchisq(wald, df = length(b), lower.tail = FALSE)
add(S1, "LMM model effect", "All", wald, p = p_wald,
    method = "lmer(score ~ model + (1|item) + (1|rater)), Wald χ²",
    text = sprintf("Wald χ²(%d) = %.1f, %s", length(b), wald, fmt_p(p_wald)))

# 1-3. Post hoc comparisons: three pairs, Bonferroni (from fixed-effect estimates and covariance, normal approximation)
nm <- names(b)                                       # model_ref<model name>
coef_of <- function(m) if (m == REF_MODEL) rep(0, length(b)) else as.numeric(nm == paste0("model_ref", m))
pairs_m <- combn(MODEL_ORDER, 2, simplify = FALSE)
for (pr in pairs_m) {
  cvec <- coef_of(pr[1]) - coef_of(pr[2])
  est <- sum(cvec * b); se <- sqrt(as.numeric(t(cvec) %*% V %*% cvec))
  p   <- 2 * pnorm(-abs(est / se)); pb <- min(1, p * length(pairs_m))
  add(S1, "Post hoc comparison (Bonferroni)", paste(pr[1], "vs", pr[2]), est, est - 1.96 * se, est + 1.96 * se, pb,
      method = "difference of LMM coefficients, z test, Bonferroni ×3",
      text = sprintf("%+.2f, %s", est, fmt_p(pb)))
}

# 1-4. Effect size d_z: scores the same rater gave to two models on the same item, paired
wide_rq <- reshape(human[, c("evaluator", "qid", "model", "mean_score")],
                   idvar = c("evaluator", "qid"), timevar = "model", direction = "wide")
dz_pairs <- list(c("Gemini 3.1 Pro", "GPT-4o"), c("Claude Sonnet 4.5", "GPT-4o"),
                 c("Gemini 3.1 Pro", "Claude Sonnet 4.5"))
for (pr in dz_pairs) {
  d <- wide_rq[[paste0("mean_score.", pr[1])]] - wide_rq[[paste0("mean_score.", pr[2])]]
  dz <- mean(d, na.rm = TRUE) / sd(d, na.rm = TRUE)
  add(S1, "Effect size d_z", paste(pr[1], "vs", pr[2]), dz,
      method = "mean / SD of differences paired by rater × item", text = sprintf("d_z = %.2f", dz))
}

# 1-5. Mean (SD) by item type and model × item type interaction (LRT, ML estimation)
for (qt in c(QTYPE_MCQ, QTYPE_SA)) {
  d <- human[human$qtype == qt, ]
  lab <- if (qt == QTYPE_MCQ) "Multiple-choice" else "Short-answer"
  for (m in MODEL_ORDER) {
    v <- d$mean_score[d$model == m]
    add(S1, paste0(lab, " mean (SD)"), m, mean(v), method = sprintf("rating level, n = %d", nrow(d)), text = msd(v))
  }
}
m_add <- lme4::lmer(mean_score ~ model_ref + qtype + (1 | qid) + (1 | evaluator), data = human, REML = FALSE)
m_int <- lme4::lmer(mean_score ~ model_ref * qtype + (1 | qid) + (1 | evaluator), data = human, REML = FALSE)
lrt <- anova(m_add, m_int)
add(S1, "Model × item type interaction", "All", lrt$Chisq[2], p = lrt[["Pr(>Chisq)"]][2],
    method = "LRT (ML), with vs without interaction",
    text = sprintf("LRT χ²(%d) = %.2f, %s", lrt$Df[2], lrt$Chisq[2], fmt_p(lrt[["Pr(>Chisq)"]][2])))

# 1-6. Multiple-choice accuracy (10 runs per item, 250 responses per model)
for (m in MODEL_ORDER) {
  v <- mcq$correct[mcq$model == m]
  add(S1, "Multiple-choice accuracy (%)", m, 100 * mean(v), method = sprintf("n = %d", length(v)),
      text = sprintf("%.1f%%", 100 * mean(v)))
}

# 1-7. GEE: correct ~ model (reference GPT-4o), item clusters, exchangeable correlation
run_gee <- function(d, label, item) {
  d <- d[order(d$qid), ]
  d$model_ref <- factor(d$model, levels = LEVELS_REF)
  d$qid_f <- factor(d$qid)
  g <- geepack::geeglm(correct ~ model_ref, id = qid_f, data = d,
                       family = binomial, corstr = "exchangeable")
  co <- summary(g)$coefficients
  for (m in setdiff(MODEL_ORDER, REF_MODEL)) {
    r <- co[paste0("model_ref", m), ]
    or <- exp(r[["Estimate"]])
    lo <- exp(r[["Estimate"]] - 1.96 * r[["Std.err"]]); hi <- exp(r[["Estimate"]] + 1.96 * r[["Std.err"]])
    add(S1, item, paste(m, "vs", REF_MODEL), or, lo, hi, r[["Pr(>|W|)"]],
        method = paste0("GEE (binomial, item clusters, exchangeable), ", label),
        text = sprintf("OR %.2f (95%% CI %.2f–%.2f), %s", or, lo, hi, fmt_p(r[["Pr(>|W|)"]])))
  }
}
run_gee(mcq, "all 750 responses", "Multiple-choice accuracy GEE")

# 1-8. Accuracy by organ system and GEE for the renal system
for (pt in names(PART_LABELS)) {
  for (m in MODEL_ORDER) {
    v <- mcq$correct[mcq$part == pt & mcq$model == m]
    add(S1, "Accuracy by organ system (%)", paste(PART_LABELS[[pt]], m, sep = " / "), 100 * mean(v),
        method = sprintf("n = %d", length(v)), text = sprintf("%.0f%%", 100 * mean(v)))
  }
}
renal <- "Renal"  # organ system value in the data
run_gee(mcq[mcq$part == renal, ], "renal, 150 responses", "Renal accuracy GEE")


# =============================================================================
# 2. By rating domain
# =============================================================================
S2 <- "2. By rating domain"
dom_col <- function(df, no) {
  hit <- grep(paste0("^", no, "\\."), names(df), value = TRUE)
  if (length(hit) != 1) stop("Column for domain ", no, " not found.")
  hit
}
for (no in names(DOMAIN_LABELS)) {
  col <- dom_col(human, no)
  for (m in MODEL_ORDER) {
    v <- human[[col]][human$model == m]
    add(S2, "Domain mean (SD)", paste(DOMAIN_LABELS[[no]], m, sep = " / "), mean(v),
        method = "rating level, professors and students pooled (n = 455 per model)", text = msd(v))
  }
}

# 2-2. Domain-wise LMM: the model of section 1 fitted separately to each domain score
#   domain score ~ model + (1|item) + (1|rater) → Wald chi-square for the model effect + three post hoc pairs
#   correction of post hoc comparisons: Bonferroni over the 3 pairs within a domain (same rule as section 1)
#   for reference, the Bonferroni P over all 18 pairs (6 domains × 3 pairs) is saved in column p_bonf18
DOM_LMM <- list()
for (no in names(DOMAIN_LABELS)) {
  col <- dom_col(human, no)
  human$y_dom <- human[[col]]
  fit_d <- lmerTest::lmer(y_dom ~ model_ref + (1 | qid) + (1 | evaluator),
                          data = human, REML = TRUE)
  b_d <- lme4::fixef(fit_d)[-1]
  V_d <- as.matrix(vcov(fit_d))[-1, -1]
  wald_d <- as.numeric(t(b_d) %*% solve(V_d) %*% b_d)
  p_wd   <- pchisq(wald_d, df = length(b_d), lower.tail = FALSE)
  add(S2, "Domain LMM model effect", DOMAIN_LABELS[[no]], wald_d, p = p_wd,
      method = "lmer(domain score ~ model + (1|item) + (1|rater)), Wald χ²",
      text = sprintf("Wald χ²(%d) = %.1f, %s", length(b_d), wald_d, fmt_p(p_wd)))

  nm_d <- names(b_d)
  coef_d <- function(m) if (m == REF_MODEL) rep(0, length(b_d)) else as.numeric(nm_d == paste0("model_ref", m))
  for (pr in pairs_m) {
    cvec <- coef_d(pr[1]) - coef_d(pr[2])
    est <- sum(cvec * b_d); se <- sqrt(as.numeric(t(cvec) %*% V_d %*% cvec))
    p   <- 2 * pnorm(-abs(est / se))
    pb  <- min(1, p * length(pairs_m))
    add(S2, "Domain post hoc comparison (Bonferroni)", paste0(DOMAIN_LABELS[[no]], " / ", pr[1], " vs ", pr[2]),
        est, est - 1.96 * se, est + 1.96 * se, pb,
        method = "difference of domain LMM coefficients, z test, Bonferroni ×3 (within domain)",
        text = sprintf("%+.2f (95%% CI %+.2f to %+.2f), %s", est, est - 1.96 * se, est + 1.96 * se, fmt_p(pb)))
    DOM_LMM[[length(DOM_LMM) + 1]] <- data.frame(
      domain = DOMAIN_LABELS[[no]], pair = paste(pr[1], "vs", pr[2]),
      diff = est, ci_low = est - 1.96 * se, ci_high = est + 1.96 * se,
      p_raw = p, p_bonf3 = pb, stringsAsFactors = FALSE)
  }
}
human$y_dom <- NULL
DOM_LMM <- do.call(rbind, DOM_LMM)
DOM_LMM$p_bonf18 <- pmin(1, DOM_LMM$p_raw * nrow(DOM_LMM))   # correction over all 18 pairs (reference)
dir.create(file.path(OUTPUT_DIR, "tables"), recursive = TRUE, showWarnings = FALSE)
write_csv_bom(DOM_LMM, file.path(OUTPUT_DIR, "tables", "domain_lmm_posthoc.csv"))

cat("\n== Domain-wise LMM post hoc comparisons (difference = first model − second model) ==\n")
print(transform(DOM_LMM, diff = round(diff, 2), ci_low = round(ci_low, 2), ci_high = round(ci_high, 2),
                p_raw = signif(p_raw, 2), p_bonf3 = signif(p_bonf3, 2), p_bonf18 = signif(p_bonf18, 2)),
      row.names = FALSE)


# =============================================================================
# 3. Between rater groups
# =============================================================================
S3 <- "3. Between rater groups"

# 3-1. Mean (SD) by group
GROUPS <- c(professor = "Professors", student = "Students")
for (g in names(GROUPS)) for (m in MODEL_ORDER) {
  v <- human$mean_score[human$role == g & human$model == m]
  add(S3, "Group mean (SD)", paste(GROUPS[[g]], m, sep = " / "), mean(v), method = "rating level", text = msd(v))
}
for (m in MODEL_ORDER) {
  v <- judge$mean_score[judge$model == m]
  add(S3, "Group mean (SD)", paste("LLM Judge", m, sep = " / "), mean(v), method = "response level (n = 35)", text = msd(v))
}

# 3-2. Group-effect LMM (same function as S Figure 3)
lmm_g <- fit_evaluator_lmm(build_ratings(human, judge))
for (i in seq_len(nrow(lmm_g))) {
  add(S3, "Rater-group effect LMM", lmm_g$model[i], lmm_g$F[i], p = lmm_g$p_group[i],
      method = "score ~ group + (1|rater) + (1|item), F test (Satterthwaite)",
      text = sprintf("F(%.0f, %.1f) = %.2f, %s", lmm_g$df_num[i], lmm_g$df_den[i], lmm_g$F[i], fmt_p(lmm_g$p_group[i])))
}

# Response (item × model) key for the item-level bootstrap
human$answer <- paste(human$qid, human$model)

# 3-3. Within-group agreement: ICC(2,1) and ICC(2,k) among professors and among students
for (g in names(GROUPS)) {
  d <- human[human$role == g, ]
  mat <- tapply(d$mean_score, list(d$answer, d$evaluator), mean)
  mat <- mat[complete.cases(mat), , drop = FALSE]
  qid_of <- sub(" .*$", "", rownames(mat))
  idx <- boot_cluster_indices(qid_of)
  est <- icc2(mat)
  bt  <- sapply(idx, function(i) icc2(mat[i, , drop = FALSE]))
  for (k in c("single", "average")) {
    ci <- ci95(bt[k, ])
    lab <- if (k == "single") "ICC(2,1)" else "ICC(2,k)"
    add(S3, paste("Within-group agreement", lab), sprintf("%s (n = %d)", GROUPS[[g]], ncol(mat)), est[[k]], ci[1], ci[2],
        method = sprintf("%d responses × %d raters, item-level bootstrap", nrow(mat), ncol(mat)),
        text = sprintf("%s = %.3f (95%% CI %s)", lab, est[[k]], ci_txt(ci[1], ci[2])))
  }
}

# 3-4. Between-group agreement: Spearman rho and ICC(2,1) of group means per response (same as Figure 3B)
ans_mean <- function(g) {
  d <- human[human$role == g, ]
  a <- aggregate(mean_score ~ qid + model, data = d, FUN = mean)
  setNames(a, c("qid", "model", g))
}
ans <- merge(merge(ans_mean("professor"), ans_mean("student"), by = c("qid", "model")),
             setNames(judge[, c("qid", "model", "mean_score")], c("qid", "model", "judge")),
             by = c("qid", "model"))
for (v in c("professor", "student", "judge")) ans[[v]] <- round(ans[[v]], 10)
idx_ans <- boot_cluster_indices(ans$qid)
PAIRS_G <- list(c("professor", "student", "Professor–Student"),
                c("professor", "judge",   "Professor–Judge"),
                c("student",   "judge",   "Student–Judge"))
for (p in PAIRS_G) {
  a <- ans[[p[1]]]; bb <- ans[[p[2]]]
  rho <- cor(a, bb, method = "spearman")
  icc <- icc2(cbind(a, bb))[["single"]]
  ci_r <- ci95(sapply(idx_ans, function(i) cor(a[i], bb[i], method = "spearman")))
  ci_i <- ci95(sapply(idx_ans, function(i) icc2(cbind(a[i], bb[i]))[["single"]]))
  add(S3, "Between-group Spearman ρ", p[3], rho, ci_r[1], ci_r[2],
      method = "group means of the 105 responses, item-level bootstrap",
      text = sprintf("ρ = %.3f (95%% CI %s)", rho, ci_txt(ci_r[1], ci_r[2])))
  add(S3, "Between-group ICC(2,1)", p[3], icc, ci_i[1], ci_i[2],
      method = "group means of the 105 responses, item-level bootstrap",
      text = sprintf("ICC(2,1) = %.3f (95%% CI %s)", icc, ci_txt(ci_i[1], ci_i[2])))
}


# =============================================================================
# 4. Judge − human (by domain)
# =============================================================================
S4 <- "4. Judge − human"
ROWS <- c(DOMAIN_LABELS, Overall = "Overall")
col_for <- function(df, no) if (no == "Overall") "mean_score" else dom_col(df, no)
ans_dom <- function(g, no) {
  d <- human[human$role == g, ]
  a <- aggregate(d[[col_for(human, no)]], by = list(qid = d$qid, model = d$model), FUN = mean)
  a$x[match(paste(judge$qid, judge$model), paste(a$qid, a$model))]
}
idx_j <- boot_cluster_indices(judge$qid)
for (no in names(ROWS)) {
  jv <- judge[[col_for(judge, no)]]
  for (g in names(GROUPS)) {
    d  <- round(jv - ans_dom(g, no), 10)
    ci <- ci95(sapply(idx_j, function(i) mean(d[i])))
    p  <- suppressWarnings(wilcox.test(d, exact = FALSE)$p.value)
    add(S4, "Judge − human score difference", paste(ROWS[[no]], paste("vs", GROUPS[[g]]), sep = " / "),
        mean(d), ci[1], ci[2], p,
        method = "105 responses, item-level bootstrap, Wilcoxon signed-rank",
        text = sprintf("%+.2f (95%% CI %+.2f to %+.2f), %s", mean(d), ci[1], ci[2], fmt_p(p)))
  }
}


# =============================================================================
# 5. Response reproducibility (BGE-M3)
# =============================================================================
S5 <- "5. Response reproducibility"
for (m in MODEL_ORDER) {
  v <- bge[["Mean Similarity"]][bge[["Model"]] == m]
  q <- quantile(v, c(.25, .5, .75))
  add(S5, "BGE-M3 similarity median [IQR]", m, q[[2]], q[[1]], q[[3]],
      method = "35 items, mean cosine similarity of the 45 pairs from 10 runs (value = median, CI columns = IQR)",
      text = sprintf("%.3f [%.3f–%.3f]", q[[2]], q[[1]], q[[3]]))
}
add(S5, "BGE-M3 similarity minimum", "All", min(bge[["Mean Similarity"]]), method = "minimum over the 105 item × model combinations",
    text = sprintf("%.3f", min(bge[["Mean Similarity"]])))


# =============================================================================
# Save and print
# =============================================================================
res <- do.call(rbind, OUT)
dir.create(file.path(OUTPUT_DIR, "tables"), recursive = TRUE, showWarnings = FALSE)
write_csv_bom(res, file.path(OUTPUT_DIR, "tables", "results_numbers.csv"))

# Summary table by model (S Table 5)
get_txt <- function(item, target) res$text[res$item == item & res$target == target]
tab <- data.frame(
  Model                 = MODEL_ORDER,
  `Human mean (SD)`     = sapply(MODEL_ORDER, function(m) get_txt("Human rating mean (SD)", m)),
  `MCQ mean (SD)`       = sapply(MODEL_ORDER, function(m) get_txt("Multiple-choice mean (SD)", m)),
  `SA mean (SD)`        = sapply(MODEL_ORDER, function(m) get_txt("Short-answer mean (SD)", m)),
  `LLM Judge mean (SD)` = sapply(MODEL_ORDER, function(m) get_txt("Group mean (SD)", paste("LLM Judge", m, sep = " / "))),
  `MCQ accuracy`        = sapply(MODEL_ORDER, function(m) get_txt("Multiple-choice accuracy (%)", m)),
  `d_z vs GPT-4o`       = sapply(MODEL_ORDER, function(m)
                            if (m == REF_MODEL) "—" else sub("^d_z = ", "", get_txt("Effect size d_z", paste(m, "vs", REF_MODEL)))),
  check.names = FALSE, row.names = NULL)
write_csv_bom(tab, file.path(OUTPUT_DIR, "tables", "table_model_summary.csv"))

# Console: "item / target : text" by section
for (s in unique(res$section)) {
  cat("\n==================== ", s, " ====================\n", sep = "")
  r <- res[res$section == s, ]
  for (it in unique(r$item)) {
    cat("\n[", it, "]\n", sep = "")
    rr <- r[r$item == it, ]
    for (i in seq_len(nrow(rr))) cat(sprintf("  %-40s %s\n", rr$target[i], rr$text[i]))
  }
}
cat("\n== Summary by model (S Table 5) ==\n"); print(tab, row.names = FALSE)
message("\nSaved: ", file.path(OUTPUT_DIR, "tables", "results_numbers.csv"),
        "\nSaved: ", file.path(OUTPUT_DIR, "tables", "table_model_summary.csv"))
