# Step 1: import Yelp business records and define the chunked review reader.
# Run from the RStudio project root. clean.R calls this script automatically.

library(dplyr)
library(stringr)
library(jsonlite)

business_file <- "data/raw/yelp_academic_dataset_business.json"
review_file <- "data/raw/yelp_academic_dataset_review.json"

stopifnot(file.exists(business_file))

business_raw <- stream_in(file(business_file), verbose = FALSE)
business_raw$good_for_meal <- business_raw$attributes$GoodForMeal
business_raw$price_range <- business_raw$attributes$RestaurantsPriceRange2

business <- business_raw |>
  select(
    business_id, name, address, city, state, postal_code,
    latitude, longitude, stars, review_count, categories, is_open,
    good_for_meal, price_range
  )

rm(business_raw)

# Restaurants are identified in clean.R before this function is called.
# A handler scans every review record while retaining only matching IDs.
read_restaurant_reviews <- function(
  restaurant_ids,
  path = review_file,
  pagesize = 10000L
) {
  stopifnot(file.exists(path), length(restaurant_ids) > 0L)
  chunks <- list()
  records_scanned <- 0L
  records_retained <- 0L

  keep_reviews <- function(chunk) {
    records_scanned <<- records_scanned + nrow(chunk)
    matching <- chunk |>
      filter(business_id %in% restaurant_ids) |>
      select(review_id, business_id, user_id, stars, date)

    if (nrow(matching) > 0L) {
      chunks[[length(chunks) + 1L]] <<- matching
      records_retained <<- records_retained + nrow(matching)
    }

    if (records_scanned %% 250000L == 0L) {
      message(
        format(records_scanned, big.mark = ","),
        " review records scanned; ",
        format(records_retained, big.mark = ","),
        " retained."
      )
    }
  }

  stream_in(
    file(path),
    handler = keep_reviews,
    pagesize = pagesize,
    verbose = FALSE
  )

  list(
    reviews = bind_rows(chunks),
    records_scanned = records_scanned
  )
}

message("Business records imported: ", format(nrow(business), big.mark = ","))

# Step 6: freeze City of New Orleans GIS responses and reuse them offline.
# Tracts are derived from the City's MVA 2023 block groups in analysis.R.
# All four City source layers contain fewer than 2,000 features.
read_geographic_inputs <- function(
  cache_dir = "data/raw/boundaries/step6_city"
) {
  source_urls <- c(
    zcta = paste0(
      "https://maps.nola.gov/server/rest/services/",
      "Reference/Reference_Layers/MapServer/1"
    ),
    block_group = paste0(
      "https://maps.nola.gov/server/rest/services/",
      "EconomicDevelopment/Market_Value_Analysis/MapServer/4"
    ),
    nsa = paste0(
      "https://maps.nola.gov/server/rest/services/",
      "Reference/Reference_Layers/MapServer/0"
    ),
    ward = paste0(
      "https://maps.nola.gov/server/rest/services/",
      "Administrative/Administrative_Layers/MapServer/3"
    )
  )
  query_url <- function(layer_url, parameters) {
    values <- vapply(
      parameters,
      function(value) utils::URLencode(as.character(value), reserved = TRUE),
      character(1)
    )
    paste0(
      layer_url, "/query?",
      paste(paste0(names(values), "=", values), collapse = "&")
    )
  }

  dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
  catalog_file <- file.path(cache_dir, "sources.json")
  if (file.exists(catalog_file)) {
    sources <- jsonlite::fromJSON(catalog_file, simplifyVector = FALSE)
  } else {
    sources <- list()
    for (key in names(source_urls)) {
      layer_url <- source_urls[[key]]
      metadata <- jsonlite::fromJSON(
        paste0(layer_url, "?f=pjson"), simplifyVector = FALSE
      )
      stopifnot(is.null(metadata$error))
      parameters <- list(where = "1=1")
      count_url <- query_url(
        layer_url, c(parameters, list(returnCountOnly = "true", f = "json"))
      )
      count_result <- jsonlite::fromJSON(count_url, simplifyVector = FALSE)
      stopifnot(
        is.null(count_result$error),
        count_result$count > 0L,
        count_result$count <= metadata$maxRecordCount
      )
      parameters <- c(parameters, list(
        outFields = "*", returnGeometry = "true", outSR = "4326", f = "geojson"
      ))
      feature_url <- query_url(layer_url, parameters)
      temporary <- tempfile(tmpdir = cache_dir, fileext = ".geojson")
      utils::download.file(
        feature_url, temporary, method = "libcurl", mode = "wb", quiet = TRUE
      )
      downloaded <- jsonlite::fromJSON(temporary, simplifyVector = FALSE)
      stopifnot(
        is.null(downloaded$error),
        identical(downloaded$type, "FeatureCollection"),
        !isTRUE(downloaded$exceededTransferLimit),
        length(downloaded$features) == count_result$count
      )
      filename <- paste0(key, ".geojson")
      path <- file.path(cache_dir, filename)
      stopifnot(file.copy(temporary, path, overwrite = TRUE))
      unlink(temporary)
      sources[[key]] <- list(
        url = layer_url, metadata = metadata, query_url = feature_url,
        count_query_url = count_url, expected_features = count_result$count,
        filename = filename, md5 = unname(tools::md5sum(path)),
        retrieved_utc = format(Sys.time(), tz = "UTC", usetz = TRUE),
        query_parameters = parameters
      )
    }
    jsonlite::write_json(
      sources, catalog_file, pretty = TRUE, auto_unbox = TRUE,
      digits = NA, null = "null"
    )
    # Return the same frozen catalog representation on first and later runs.
    sources <- jsonlite::fromJSON(catalog_file, simplifyVector = FALSE)
  }

  stopifnot(setequal(names(sources), names(source_urls)))
  layers <- list()
  for (key in names(source_urls)) {
    entry <- sources[[key]]
    path <- file.path(cache_dir, entry$filename)
    stopifnot(
      identical(entry$url, source_urls[[key]]),
      file.exists(path),
      identical(unname(tools::md5sum(path)), entry$md5)
    )
    layers[[key]] <- sf::st_read(path, quiet = TRUE)
    stopifnot(nrow(layers[[key]]) == entry$expected_features)
  }
  list(layers = layers, sources = sources)
}
