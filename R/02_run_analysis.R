# ============================================================================
# 02_run_analysis.R
# ----------------------------------------------------------------------------
# Connects to the SQLite database, runs the queries stored in the .sql files
# and exports the results to CSV. Also prints a short summary to the console.
#
# Good practice on display: the SQL lives in versioned, reviewable .sql files
# rather than buried in R strings. R acts as the orchestrator.
#
# Usage:  Rscript R/02_run_analysis.R   (run 01_build_database.R first)
# ============================================================================

suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
})

db_path <- "output/clinical.db"
stopifnot(file.exists(db_path))   # make sure the database was built

con <- dbConnect(RSQLite::SQLite(), db_path)
on.exit(dbDisconnect(con))        # close the connection even on error

# Read a .sql file and run it as a single query (one SELECT statement).
run_sql_file <- function(con, path) {
  sql <- paste(readLines(path, warn = FALSE), collapse = "\n")
  dbGetQuery(con, sql)
}

# --- 1) Clinical trial eligibility matching --------------------------------
message("== Trial participant identification ==")
eligible <- run_sql_file(con, "sql/trial_eligibility.sql")
message(sprintf("Eligible patients found: %d\n", nrow(eligible)))
print(eligible)

write.csv(eligible, "output/eligible_participants.csv", row.names = FALSE)
message("-> saved to output/eligible_participants.csv\n")

# --- 2) Cohort analytics ----------------------------------------------------
# This file holds several queries separated by ';'. Split and run each one,
# naming the outputs.
message("== Cohort analytics / reporting ==")
raw <- paste(readLines("sql/cohort_analytics.sql", warn = FALSE), collapse = "\n")

# strip comment lines and split on ';'
no_comments <- gsub("(?m)^\\s*--.*$", "", raw, perl = TRUE)
statements  <- trimws(strsplit(no_comments, ";")[[1]])
statements  <- statements[nchar(statements) > 0]

labels <- c("demographics", "top_diagnoses", "htn_prevalence_by_age",
            "monthly_encounters", "mean_bp_hypertensive")

for (i in seq_along(statements)) {
  res <- dbGetQuery(con, statements[i])
  nm  <- if (i <= length(labels)) labels[i] else paste0("query_", i)
  message(sprintf("\n--- Q%d: %s (%d rows) ---", i, nm, nrow(res)))
  print(utils::head(res, 10))
  write.csv(res, sprintf("output/report_%02d_%s.csv", i, nm), row.names = FALSE)
}

message("\nAll reports exported to output/. Done.")
