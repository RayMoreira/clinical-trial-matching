# ============================================================================
# 01_build_database.R
# ----------------------------------------------------------------------------
# Loads the synthetic EHR CSV files (Synthea) and builds a relational SQLite
# database with sensible types and indexes on the join keys.
#
# Why SQLite: it's a real SQL engine, embedded, with no server to install.
# The SQL used downstream (CTEs, JOINs, window functions) is standard and
# transfers directly to enterprise engines such as MS SQL Server.
#
# Usage:  Rscript R/01_build_database.R
# ============================================================================

# install.packages(c("DBI", "RSQLite", "readr"))   # run once if needed
suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
  library(readr)
})

data_dir <- "data"
db_path  <- "output/clinical.db"
dir.create("output", showWarnings = FALSE)

# Rebuild from scratch so the script is idempotent
if (file.exists(db_path)) file.remove(db_path)

con <- dbConnect(RSQLite::SQLite(), db_path)

# Synthea writes headers in upper case; lower-case them so the SQL reads clean.
#
# IMPORTANT: read every column as character. If readr is allowed to guess
# types, it parses BIRTHDATE/START/STOP as Date/POSIXct, and RSQLite then
# stores those as numbers (days/seconds since 1970). SQLite's julianday()
# and substr() expect ISO text like '1985-10-13', so keeping the dates as
# plain strings is what makes the age math and the month grouping correct.
read_norm <- function(name) {
  df <- readr::read_csv(file.path(data_dir, paste0(name, ".csv")),
                        col_types = readr::cols(.default = readr::col_character()))
  names(df) <- tolower(names(df))
  df
}

tables <- c("patients", "encounters", "conditions",
            "observations", "medications", "procedures", "careplans")

message("Loading CSVs into SQLite...")
for (t in tables) {
  df <- read_norm(t)
  dbWriteTable(con, t, df, overwrite = TRUE)
  message(sprintf("  %-14s %7d rows", t, nrow(df)))
}

# Index the foreign keys. In a real EHR the child tables reference the patient
# via the PATIENT column; indexing these keys makes the JOINs fast, the same
# thing we'd do in a production warehouse.
message("Creating indexes on join keys...")
idx <- c(
  "CREATE INDEX IF NOT EXISTS ix_enc_patient  ON encounters(patient)",
  "CREATE INDEX IF NOT EXISTS ix_cond_patient ON conditions(patient)",
  "CREATE INDEX IF NOT EXISTS ix_obs_patient  ON observations(patient)",
  "CREATE INDEX IF NOT EXISTS ix_obs_desc     ON observations(description)",
  "CREATE INDEX IF NOT EXISTS ix_med_patient  ON medications(patient)",
  "CREATE INDEX IF NOT EXISTS ix_proc_patient ON procedures(patient)"
)
for (s in idx) dbExecute(con, s)

n_pat <- dbGetQuery(con, "SELECT COUNT(*) AS n FROM patients")$n
message(sprintf("\nDatabase built at '%s' with %d patients.", db_path, n_pat))

dbDisconnect(con)
message("Done.")
