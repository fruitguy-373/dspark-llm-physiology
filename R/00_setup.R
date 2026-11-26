# =============================================================================
# 00_setup.R  — shared settings for all figures
#
# Each figure script loads this file at the top with source("R/00_setup.R").
# Change colors, order, fonts, sizes, and output settings here only.
# Re-run the figure scripts afterwards and the change applies to every figure.
# =============================================================================

# ---- Packages ---------------------------------------------------------------
# Install once:  install.packages("ggplot2")
library(ggplot2)


# ---- Model order and colors -------------------------------------------------
# Order: left-to-right order on the x axis and legend order; models are in score order (as in S Tables 5–6 and Results)
MODEL_ORDER <- c("Gemini 3.1 Pro", "Claude Sonnet 4.5", "GPT-4o")

# Colors are matched to model names (a color follows its model if the order changes)
# Okabe-Ito palette (colorblind-safe). All data colors are taken from this palette
MODEL_COLORS <- c(
  "Claude Sonnet 4.5" = "#D55E00",  # vermillion
  "GPT-4o"            = "#0072B2",  # blue
  "Gemini 3.1 Pro"      = "#009E73"   # bluish green
)


# ---- Organ system names and order --------------------------------------------
# Organ system value in the data → label shown in figures (shown in this order on the x axis)
PART_LABELS <- c(
  "Gastrointestinal" = "Gastrointestinal",
  "Cardiovascular"   = "Cardiovascular",
  "Respiratory"      = "Respiratory",
  "Renal"            = "Renal",
  "Endocrine"        = "Endocrine"
)


# ---- Rating domain names and order ------------------------------------------
# Domain number in the data (1–6) → short label shown in figures (shown in this order)
# Full names are given in the rubric table of the manuscript.
DOMAIN_LABELS <- c(
  "1" = "Accuracy",    # Accuracy & Scientific Validity
  "2" = "Relevance",   # Relevance & Focus
  "3" = "Evidence",    # Evidence & Educational Grounding
  "4" = "Clarity",     # Clarity & Communication
  "5" = "Utility",     # Educational Utility
  "6" = "Safety"       # Safety & Misleading Risk
)


# ---- Dot plot (dumbbell) ----------------------------------------------------
DOT_SIZE        <- 4.5       # point size
DOT_STROKE      <- 0.6       # point border width (white border separates overlapping points)
SEGMENT_COLOR   <- "#000000" # line joining the lowest and highest score in each domain (thin black)
SEGMENT_WIDTH   <- 0.5       # width of that line
SHOW_DOT_LABELS <- FALSE     # show score labels above points (TRUE to show)
DOT_LABEL_SIZE  <- 2.8       # label size (mm, about 8 pt)


# ---- Agreement coefficient colors -------------------------------------------
# Only the names (order) are used in the current figures; the colors are not used
# "ρ" = Greek letter rho
METRIC_COLORS <- c(
  "Spearman ρ" = "#000000",
  "ICC(2,1)"        = "#56B4E9"
)


# ---- Rater pair colors (Figure 3, panel B) ----------------------------------
# Human–human pair (professor–student) in sky blue; pairs with the judge use the
# rater-group colors (professors reddish purple, students orange)
# (Black is not used: with bar transparency it looks grey and hides the black error bars)
# Okabe-Ito colors that do not overlap with the model colors; same as HUMAN_GROUP_COLORS (S Figure 4)
# "–" = en dash. Names must match PAIRS in fig_evaluator_agreement.R
PAIR_COLORS <- c(
  "Professor–Student" = "#56B4E9",  # sky blue
  "Professor–Judge"   = "#CC79A7",  # reddish purple
  "Student–Judge"     = "#E69F00"   # orange
)


# ---- Human rater groups (Judge − human difference figure) -------------------
HUMAN_GROUP_COLORS <- c("vs Professors" = "#CC79A7", "vs Students" = "#E69F00")  # professors reddish purple, students orange
HUMAN_GROUP_SHAPES <- c("vs Professors" = 21,       "vs Students" = 24)  # 21 circle, 24 triangle


# ---- 95% confidence intervals (bootstrap) -----------------------------------
BOOT_N    <- 2000   # number of bootstrap resamples
BOOT_SEED <- 2026   # same seed gives the same CIs on every run
ERRORBAR_WIDTH <- 0.08   # width of error bar end caps
ERRORBAR_LINE  <- 0.4    # error bar line width

# Row indices for item-level (cluster) bootstrap
#   cluster: item ID of each row (the three model responses to an item are resampled together)
#   returns: list of length BOOT_N; each element holds the resampled row indices
boot_cluster_indices <- function(cluster, B = BOOT_N, seed = BOOT_SEED) {
  rows_by_cluster <- split(seq_along(cluster), cluster)
  ids <- names(rows_by_cluster)
  set.seed(seed)
  lapply(seq_len(B), function(b) {
    unlist(rows_by_cluster[sample(ids, length(ids), replace = TRUE)],
           use.names = FALSE)
  })
}

# Bootstrap values → 95% percentile confidence interval
ci95 <- function(v) unname(quantile(v, c(0.025, 0.975), na.rm = TRUE))


# ---- Bars -------------------------------------------------------------------
BAR_ALPHA     <- 0.70      # bar transparency (lower = softer color)
BAR_WIDTH     <- 0.75      # width of a group of three model bars
BAR_DODGE     <- 0.80      # spacing of bars within a group (larger than BAR_WIDTH leaves gaps)
BAR_LABEL_SIZE <- 3.2      # label size above bars (mm, about 9 pt)
SHOW_BAR_LABELS <- TRUE    # show values above bars (FALSE to hide; applies to all bar charts)


# ---- Box plots and points ---------------------------------------------------
BOX_ALPHA      <- 0.55     # box transparency (0 = transparent, 1 = opaque)
BOX_WIDTH      <- 0.50     # box width
BOX_LINE_COLOR <- "black"  # box outline and median line color

SHOW_SIG_BRACKETS <- TRUE  # significance brackets (*** etc.) above box plots (FALSE to hide)

POINT_COLOR    <- "black"
POINT_SIZE     <- 1.6
POINT_ALPHA    <- 0.65
JITTER_WIDTH   <- 0.12     # horizontal jitter of points
JITTER_SEED    <- 1        # same seed gives the same point positions on every run


# ---- Font and theme ---------------------------------------------------------
FONT_FAMILY <- "sans"      # shown as Arial on Windows
BASE_SIZE   <- 11          # base font size (pt)
SHOW_TITLE  <- FALSE       # FALSE removes figure titles (manuscript version)

theme_paper <- function() {
  # theme_classic: no box around the panel, only the left and bottom axis lines
  theme_classic(base_size = BASE_SIZE, base_family = FONT_FAMILY) +
    theme(
      axis.line          = element_line(color = "black", linewidth = 0.4),
      axis.ticks         = element_line(color = "black", linewidth = 0.4),
      panel.grid.major.x = element_blank(),
      panel.grid.minor   = element_blank(),
      panel.grid.major.y = element_line(color = "grey85", linetype = "dashed",
                                        linewidth = 0.3),
      plot.title   = element_text(face = "bold", hjust = 0.5),
      axis.title.x = element_text(margin = margin(t = 8)),
      axis.title.y = element_text(margin = margin(r = 8)),
      axis.text    = element_text(color = "black"),
      # Legend: slightly smaller text, small margins (position is set in each figure)
      legend.position = "none",
      legend.text     = element_text(size = BASE_SIZE - 1),
      legend.key.size = unit(0.4, "cm"),
      legend.margin   = margin(0, 0, 0, 0),
      legend.box.margin = margin(0, 0, -4, 0),
      # Panel tags A, B: top-left corner of each panel, bold
      plot.tag          = element_text(face = "bold", size = BASE_SIZE + 3,
                                       hjust = 0, vjust = 1),
      plot.tag.position = c(0.005, 0.995)
    )
}


# ---- Output -----------------------------------------------------------------
FIG_WIDTH   <- 7       # inches
FIG_HEIGHT  <- 4.5     # inches
FIG_DPI     <- 600     # TIFF and PNG resolution
FIG_FORMATS <- c("pdf", "tiff", "png")
OUTPUT_DIR  <- "output"

# Save one figure into a subfolder per format
#   output/png/name.png,  output/pdf/name.pdf,  output/tiff/name.tiff
save_figure <- function(plot, name,
                        width = FIG_WIDTH, height = FIG_HEIGHT) {
  for (ext in FIG_FORMATS) {
    folder <- file.path(OUTPUT_DIR, ext)
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)  # create the folder if missing
    path <- file.path(folder, paste0(name, ".", ext))
    if (ext == "tiff") {
      ggsave(path, plot, width = width, height = height, dpi = FIG_DPI,
             compression = "lzw")
    } else if (ext == "pdf") {
      # cairo device: special characters such as rho and en dash render correctly in PDF
      pdf_device <- if (capabilities("cairo")) cairo_pdf else "pdf"
      ggsave(path, plot, width = width, height = height, device = pdf_device)
    } else {
      ggsave(path, plot, width = width, height = height, dpi = FIG_DPI)
    }
    message("Saved: ", path)
  }
}
