# =============================================================================
# fig_domain_by_model.R  — model scores by rating domain (human ratings), dumbbell dot plot (Figure 2)
#
# Six rating domains on the y axis, mean score (3–5) on the x axis.
# Each domain shows the three models as points, with a line from the lowest to the highest.
#   → output/domain_by_model.(pdf/tiff/png)
#
# Data (data/ folder):
#   - domain_by_model.csv
#     columns: domain, Gemini 3.1 Pro, Claude Sonnet 4.5, GPT-4o, p:Gem-Cla, p:Gem-GPT, p:Cla-GPT
#     domain values: "1.Accuracy" to "6.Safety"  (the p columns are not used)
# =============================================================================

source("R/00_setup.R")


# ---- 1. Read data -----------------------------------------------------------
dom_raw <- read.csv("data/domain_by_model.csv",
                    check.names = FALSE, fileEncoding = "UTF-8-BOM")

# Take the leading number (1–6) of the domain name and match it to the short label
dom_raw$domain_no <- sub("^\\s*([0-9]+).*$", "\\1", dom_raw$domain)

if (!all(names(DOMAIN_LABELS) %in% dom_raw$domain_no)) {
  stop("Domain numbers 1-6 not found. Domain values read: ",
       paste(dom_raw$domain, collapse = ", "))
}

# Wide table (domain × model columns) → long table (one row = one domain × one model)
dom <- do.call(rbind, lapply(MODEL_ORDER, function(m) {
  if (!m %in% names(dom_raw)) stop("Model column not found in the CSV: ", m)
  data.frame(domain_no = dom_raw$domain_no, model = m, score = dom_raw[[m]])
}))

# Domain order reversed so that Accuracy is at the top and Safety at the bottom
# (ggplot fills the y axis from the bottom)
dom$domain <- factor(DOMAIN_LABELS[dom$domain_no], levels = rev(DOMAIN_LABELS))
dom$model  <- factor(dom$model, levels = MODEL_ORDER)

# Lowest and highest score per domain (for the connecting line)
seg <- do.call(rbind, lapply(split(dom, dom$domain), function(d) {
  data.frame(domain = d$domain[1], lo = min(d$score), hi = max(d$score))
}))


# ---- 2. Figure --------------------------------------------------------------
X_RANGE <- c(3, 5)      # x-axis range (lowest value 3.34)
X_STEP  <- 0.5          # x-axis tick interval

if (any(dom$score < X_RANGE[1] | dom$score > X_RANGE[2])) {
  warning("Some scores are outside the x-axis range → widen X_RANGE.")
}

title_text <- if (SHOW_TITLE) "Model Scores by Evaluation Domain (Human Evaluation)" else NULL

fig_dom <- ggplot(dom, aes(x = score, y = domain)) +
  # Line from the lowest to the highest score in each domain
  geom_segment(data = seg,
               aes(x = lo, xend = hi, y = domain, yend = domain),
               inherit.aes = FALSE,
               color = SEGMENT_COLOR, linewidth = SEGMENT_WIDTH,
               lineend = "round") +
  # One point per model (shape 21 = filled circle with white border)
  geom_point(aes(fill = model), shape = 21, size = DOT_SIZE,
             color = "white", stroke = DOT_STROKE) +
  scale_fill_manual(values = MODEL_COLORS) +
  coord_cartesian(xlim = X_RANGE) +
  scale_x_continuous(breaks = seq(X_RANGE[1], X_RANGE[2], by = X_STEP)) +
  labs(title = title_text,
       x = "Mean Score (1–5)",   # – = en dash
       y = NULL,
       fill = NULL) +
  theme_paper() +
  theme(
    legend.position    = "top",
    # Horizontal plot: vertical grid lines instead of horizontal ones
    panel.grid.major.y = element_blank(),
    panel.grid.major.x = element_line(color = "grey80", linetype = "dashed",
                                      linewidth = 0.3),
    axis.text.y        = element_text(size = BASE_SIZE)
  ) +
  # Legend points the same size as the plotted points
  guides(fill = guide_legend(override.aes = list(size = DOT_SIZE)))

# Score labels above points (only when SHOW_DOT_LABELS <- TRUE in 00_setup.R)
if (SHOW_DOT_LABELS) {
  fig_dom <- fig_dom +
    geom_text(aes(label = sprintf("%.2f", score)),
              vjust = -1.3, size = DOT_LABEL_SIZE, family = FONT_FAMILY)
}

print(fig_dom)   # preview in the RStudio Plots pane
save_figure(fig_dom, "domain_by_model", height = 4)


# ---- 3. Table printed to the Console ----------------------------------------
cat("\n== Mean score by rating domain ==\n")
tab <- xtabs(score ~ domain + model, data = dom)
print(round(tab[rev(rownames(tab)), ], 3))   # Accuracy at the top
