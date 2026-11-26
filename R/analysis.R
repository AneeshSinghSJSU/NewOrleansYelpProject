# Steps 3–12: preparation, Bayesian ratings, geography, review thresholds and top-10 maps.
# Run source("R/analysis.R") from the RStudio project root.
# clean.R loads import.R and reuses the saved complete review table.

source("R/clean.R")
library(tidyr)
library(ggplot2)

# 1. Define every cuisine label included in this project's European group.
# Labels are matched exactly after normalizing capitalization and whitespace.
# Turkish, Russian, and Mediterranean are explicitly included as requested.
# Mediterranean qualifies with the Restaurants label and recorded price range;
# no additional European cuisine label is required.
# British/English have no matches in this filtered dataset.
selected_categories <- c(
  "basque", "french", "german", "greek", "irish", "italian",
  "mediterranean", "modern european", "polish", "russian", "spanish", "turkish",
  "ukrainian"
)

# Build all four category-reference lists from their documented cohorts.
# Normalize labels and count a business once per category.
category_counts_for <- function(locations) {
  locations |>
    select(business_id, categories) |>
    filter(!is.na(categories)) |>
    separate_longer_delim(categories, delim = ",") |>
    mutate(category = str_to_lower(str_squish(categories))) |>
    filter(category != "") |>
    select(business_id, category) |>
    distinct() |>
    count(category, name = "locations") |>
    arrange(category)
}

write_category_reference <- function(counts, title, scope, path) {
  lines <- paste0(
    counts$category, " — ",
    format(counts$locations, big.mark = ",", trim = TRUE),
    " locations"
  )
  writeLines(
    c(
      title, "",
      paste("Distinct category labels:", nrow(counts)),
      scope,
      "Each location is counted once per category; categories overlap.",
      "Counts use Yelp city labels, before an official spatial boundary join.",
      "", "ALPHABETICAL LIST", "", lines
    ),
    path,
    useBytes = TRUE
  )
}

all_business_category_counts <- category_counts_for(new_orleans_businesses)
restaurant_category_counts <- category_counts_for(all_new_orleans_restaurants)
priced_business_category_counts <- category_counts_for(
  priced_new_orleans_businesses
)
priced_restaurant_category_counts <- category_counts_for(restaurants_with_price)

write_category_reference(
  all_business_category_counts,
  "All category labels on New Orleans businesses",
  "Cohort: every New Orleans, LA business, regardless of price or business type.",
  "data/new_orleans/new_orleans_all_categories.txt"
)
write_category_reference(
  restaurant_category_counts,
  "All category labels on New Orleans restaurant businesses",
  "Cohort: New Orleans, LA businesses with the exact Restaurants label.",
  "data/new_orleans/new_orleans_restaurant_categories.txt"
)
write_category_reference(
  priced_business_category_counts,
  "New Orleans category labels at locations with recorded price ranges",
  paste(
    "Cohort: New Orleans, LA businesses with a recorded",
    "RestaurantsPriceRange2 value, regardless of business type."
  ),
  "data/new_orleans/new_orleans_categories_with_price.txt"
)
write_category_reference(
  priced_restaurant_category_counts,
  "New Orleans restaurant category labels with recorded price ranges",
  paste(
    "Cohort: New Orleans, LA businesses with both the Restaurants label",
    "and a recorded RestaurantsPriceRange2 value."
  ),
  "data/new_orleans/new_orleans_restaurant_categories_with_price.txt"
)

# 3. Split the labels and count each business once per category.
restaurant_categories <- restaurants_with_price |>
  select(business_id, categories) |>
  separate_longer_delim(categories, delim = ",") |>
  mutate(category = str_to_lower(str_squish(categories))) |>
  select(business_id, category) |>
  distinct()

all_category_counts <- restaurant_categories |>
  count(category, name = "restaurants", sort = TRUE)

european_matches <- restaurant_categories |>
  filter(category %in% selected_categories)

european_category_counts <- european_matches |>
  count(category, name = "restaurants", sort = TRUE)

# ANY ONE selected cuisine label is sufficient; matching several does not
# give the restaurant extra weight in a later area-level mean.
european_labels_by_business <- european_matches |>
  group_by(business_id) |>
  summarise(
    european_labels = paste(sort(category), collapse = ", "),
    .groups = "drop"
  )

selected_restaurants <- restaurants_with_price |>
  inner_join(european_labels_by_business, by = "business_id")

# 4. Count category pairs that occur at the same restaurant.
# The many-to-many join intentionally compares a restaurant's labels.
# Each unordered pair is counted once per restaurant.
european_category_pairs <- european_matches |>
  inner_join(
    european_matches,
    by = "business_id",
    suffix = c("_1", "_2"),
    relationship = "many-to-many"
  ) |>
  filter(category_1 < category_2) |>
  count(category_1, category_2, name = "restaurants", sort = TRUE)

# 5. Verify Step 3 coverage using ZIP codes, as specified for this project.
# All counts here use the selected European/Mediterranean restaurants.
# ZIP-code groups use Yelp's postal_code field. Spatial ZCTA assignment
# and the later geographic-system comparison are separate tasks.
postal_code_counts <- selected_restaurants |>
  count(postal_code, name = "restaurants", sort = TRUE)

zip_code_counts <- selected_restaurants |>
  filter(!is.na(postal_code), postal_code != "") |>
  count(postal_code, name = "restaurants") |>
  rename(zip_code = postal_code) |>
  arrange(zip_code)

seven_area_requirement_met <- nrow(zip_code_counts) >= 7L
stopifnot(nrow(selected_restaurants) >= 10L, seven_area_requirement_met)

selection_summary <- tibble(
  price_qualified_restaurants = nrow(restaurants_with_price),
  european_cuisine_labels = nrow(european_category_counts),
  selected_restaurant_count = nrow(selected_restaurants),
  distinct_postal_codes = n_distinct(
    selected_restaurants$postal_code, na.rm = TRUE
  ),
  missing_coordinates = sum(
    is.na(selected_restaurants$latitude) |
      is.na(selected_restaurants$longitude)
  ),
  seven_zip_requirement_met = seven_area_requirement_met
)

# The following dish and venue labels do not qualify on their own.
# A restaurant with one of these labels still qualifies if it ALSO has
# any of the 13 selected cuisine labels.
not_standalone_qualifiers <- c(
  "pizza", "pasta shops", "creperies", "fondue",
  "gelato", "fish & chips", "tapas bars", "tapas/small plates",
  "brasseries", "gastropubs", "pubs", "irish pub"
)

european_category_analysis <- list(
  research_question = paste(
    "Where can someone find the best European and Mediterranean food in New Orleans,",
    "and which ZIP code is best for finding it?"
  ),
  selected_categories = selected_categories,
  inclusion_rule = paste(
    "New Orleans, LA restaurant; recorded RestaurantsPriceRange2;",
    "at least one exact selected cuisine label; all snapshot",
    "open/closed statuses retained; one row per business."
  ),
  selection_summary = selection_summary,
  all_category_counts = all_category_counts,
  category_counts = european_category_counts,
  category_pairs = european_category_pairs,
  postal_code_counts = postal_code_counts,
  geographic_system = "ZIP codes from Yelp postal_code",
  zip_code_counts = zip_code_counts,
  seven_area_requirement_met = seven_area_requirement_met,
  not_standalone_qualifiers = not_standalone_qualifiers,
  absent_example_labels = c("english", "british"),
  geography_status = paste(
    "Step 3 uses ZIP-code groups:", nrow(zip_code_counts),
    "distinct recorded ZIP codes satisfy the seven-area minimum.",
    "Spatial joins and the later geographic-system comparison remain separate tasks."
  ),
  category_reference = "https://docs.developer.yelp.com/docs/resources-categories"
)

# 6. Save the selected businesses and the evidence behind the selection.
dir.create("data/new_orleans", recursive = TRUE, showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)

saveRDS(
  selected_restaurants,
  "data/new_orleans/european_restaurants.rds",
  compress = "xz"
)
saveRDS(
  european_category_analysis,
  "data/new_orleans/european_category_analysis.rds",
  compress = "xz"
)

category_plot <- ggplot(
  european_category_counts,
  aes(x = reorder(str_to_title(category), restaurants), y = restaurants)
) +
  geom_col(fill = "#245D73", width = 0.72) +
  geom_text(aes(label = restaurants), hjust = -0.2, size = 3.8) +
  coord_flip() +
  scale_y_continuous(expand = expansion(mult = c(0, 0.12))) +
  labs(
    title = "European and Mediterranean cuisine labels in New Orleans",
    subtitle = "Restaurants with recorded price ranges; category labels overlap",
    x = NULL,
    y = "Restaurants"
  ) +
  theme_minimal(base_size = 12) +
  theme(panel.grid.major.y = element_blank())

ggsave(
  "figures/european_category_counts.png",
  plot = category_plot,
  width = 9,
  height = 6,
  dpi = 150,
  bg = "white"
)

print(selection_summary, width = 120)
print(as_tibble(european_category_counts), n = Inf)
print(as_tibble(european_category_pairs), n = Inf)

# Step 4, review filtering: keep every review for the selected business IDs.
# semi_join() filters rows without duplicating reviews or adding business columns.
european_reviews <- new_orleans_reviews |>
  semi_join(selected_restaurants, by = "business_id")

stopifnot(
  nrow(european_reviews) > 0L,
  !anyDuplicated(european_reviews$review_id),
  all(european_reviews$business_id %in% selected_restaurants$business_id),
  all(selected_restaurants$business_id %in% european_reviews$business_id)
)

saveRDS(
  european_reviews,
  "data/new_orleans/european_reviews.rds",
  compress = "xz"
)

european_review_checks <- tibble(
  reviews = nrow(european_reviews),
  restaurants = n_distinct(european_reviews$business_id),
  duplicate_review_ids = sum(duplicated(european_reviews$review_id)),
  unrelated_business_ids = sum(
    !european_reviews$business_id %in% selected_restaurants$business_id
  )
)
print(european_review_checks)

# Step 5: compare Yelp's city label with the 2024 Census place containing
# each selected restaurant's coordinates. Keep every selected restaurant.
# The unmodified Census input is cached under data/raw, which Git ignores.
boundary_file <- "data/raw/boundaries/louisiana_places_2024.rds"
if (file.exists(boundary_file)) {
  louisiana_places <- readRDS(boundary_file)
} else {
  louisiana_places <- tigris::places(
    state = "LA", cb = TRUE, year = 2024, class = "sf"
  )
  dir.create(dirname(boundary_file), recursive = TRUE, showWarnings = FALSE)
  saveRDS(louisiana_places, boundary_file, compress = "xz")
}

stopifnot(
  inherits(louisiana_places, "sf"),
  all(louisiana_places$STATEFP == "22"),
  !anyDuplicated(louisiana_places$GEOID),
  all(sf::st_is_valid(louisiana_places)),
  !anyDuplicated(selected_restaurants$business_id),
  all(is.finite(selected_restaurants$longitude)),
  all(is.finite(selected_restaurants$latitude))
)

# Yelp longitude/latitude use WGS84 (EPSG:4326); the Census source is NAD83.
# Transform the polygons so the point and polygon coordinate systems agree.
place_boundaries <- louisiana_places |>
  sf::st_transform(4326) |>
  select(GEOID, place_name = NAME)
restaurant_points <- selected_restaurants |>
  sf::st_as_sf(
    coords = c("longitude", "latitude"), crs = 4326, remove = FALSE
  )

# An overlapping polygon must not silently duplicate a restaurant.
place_hits <- sf::st_within(restaurant_points, place_boundaries)
stopifnot(all(lengths(place_hits) <= 1L))

restaurants_with_place <- restaurant_points |>
  sf::st_join(place_boundaries, join = sf::st_within, left = TRUE) |>
  mutate(
    city_place_status = case_when(
      is.na(place_name) ~ "No containing Census place",
      str_to_lower(str_squish(city)) ==
        str_to_lower(str_squish(place_name)) ~ "Match",
      TRUE ~ "Different place name"
    )
  )

stopifnot(
  nrow(restaurants_with_place) == nrow(selected_restaurants),
  identical(restaurants_with_place$business_id, selected_restaurants$business_id)
)

city_place_comparison <- restaurants_with_place |>
  sf::st_drop_geometry() |>
  count(city, place_name, city_place_status, name = "restaurants", sort = TRUE)

# Include unmatched points as well as different names in the review table.
# No source city, ZIP, address, coordinate, or selection is corrected here.
city_place_mismatches <- restaurants_with_place |>
  sf::st_drop_geometry() |>
  filter(city_place_status != "Match") |>
  select(
    business_id, business_name, address, city, place_name, city_place_status,
    state, postal_code, latitude, longitude, GEOID, everything()
  ) |>
  arrange(place_name, business_name, business_id)

saveRDS(
  restaurants_with_place,
  "data/new_orleans/european_restaurants_with_place.rds",
  compress = "xz"
)
saveRDS(
  city_place_comparison,
  "data/new_orleans/city_place_comparison.rds",
  compress = "xz"
)
saveRDS(
  city_place_mismatches,
  "data/new_orleans/city_place_mismatches.rds",
  compress = "xz"
)

print(as_tibble(city_place_comparison), n = Inf, width = Inf)
print(
  as_tibble(city_place_mismatches |>
    select(business_id, business_name, address, postal_code, city, place_name)),
  n = Inf, width = Inf
)

# Step 5: adopt the strict New Orleans geographic filter going forward.
# place_boundaries already renames Census NAME to place_name and uses EPSG:4326.
# Preserve the original 255 city-label candidates for the preceding steps.
new_orleans_boundary <- place_boundaries |>
  filter(place_name == "New Orleans")

new_orleans_map_data <- restaurants_with_place |>
  filter(place_name == "New Orleans")

strict_geography_exclusions <- restaurants_with_place |>
  sf::st_drop_geometry() |>
  filter(!business_id %in% new_orleans_map_data$business_id) |>
  arrange(place_name, business_name, business_id)

geography_summary <- function(locations, selection_label) {
  tibble(
    selection = selection_label,
    restaurants = nrow(locations),
    matching_city_place = sum(locations$city_place_status == "Match"),
    different_city_place = sum(
      locations$city_place_status == "Different place name"
    ),
    unmatched_places = sum(is.na(locations$place_name)),
    recorded_zip_codes = n_distinct(locations$postal_code, na.rm = TRUE)
  )
}

strict_geography_comparison <- bind_rows(
  geography_summary(restaurants_with_place, "Original city-label selection"),
  geography_summary(new_orleans_map_data, "Within New Orleans Census place")
)

stopifnot(
  nrow(new_orleans_boundary) == 1L,
  nrow(new_orleans_map_data) + nrow(strict_geography_exclusions) ==
    nrow(restaurants_with_place),
  !anyDuplicated(new_orleans_map_data$business_id),
  all(lengths(sf::st_within(new_orleans_map_data, new_orleans_boundary)) == 1L),
  all(new_orleans_map_data$city_place_status == "Match")
)

saveRDS(
  new_orleans_map_data,
  "data/new_orleans/european_restaurants_strict_new_orleans.rds",
  compress = "xz"
)
saveRDS(
  strict_geography_comparison,
  "data/new_orleans/strict_geography_comparison.rds",
  compress = "xz"
)

# These are the active restaurant and review objects for subsequent steps.
# Keep the pre-boundary candidate files intact for reproducibility.
analysis_restaurants <- new_orleans_map_data
analysis_reviews <- european_reviews |>
  semi_join(sf::st_drop_geometry(analysis_restaurants), by = "business_id")

stopifnot(
  !anyDuplicated(analysis_reviews$review_id),
  setequal(analysis_reviews$business_id, analysis_restaurants$business_id),
  !anyNA(analysis_reviews$stars),
  all(analysis_reviews$stars %in% 1:5)
)

saveRDS(
  analysis_reviews,
  "data/new_orleans/european_reviews_strict_new_orleans.rds",
  compress = "xz"
)

analysis_cohort_checks <- tibble(
  restaurants = nrow(analysis_restaurants),
  reviews = nrow(analysis_reviews),
  recorded_zip_codes = n_distinct(analysis_restaurants$postal_code),
  city_place_mismatches = sum(
    analysis_restaurants$city_place_status != "Match"
  ),
  unmatched_places = sum(is.na(analysis_restaurants$place_name)),
  duplicate_review_ids = sum(duplicated(analysis_reviews$review_id)),
  unrelated_reviews = sum(
    !analysis_reviews$business_id %in% analysis_restaurants$business_id
  ),
  restaurants_without_reviews = sum(
    !analysis_restaurants$business_id %in% analysis_reviews$business_id
  )
)
print(analysis_cohort_checks, width = Inf)

# The saved column is business_stars; Bayesian ratings are still pending.
strict_new_orleans_map <- ggplot() +
  geom_sf(data = new_orleans_boundary, fill = "grey95", color = "grey35") +
  geom_sf(
    data = new_orleans_map_data,
    aes(color = business_stars),
    alpha = 0.65,
    size = 1.5
  ) +
  scale_color_viridis_c(option = "C", limits = c(1, 5)) +
  labs(
    title = "European and Mediterranean restaurants within New Orleans",
    subtitle = paste(
      nrow(new_orleans_map_data),
      "restaurants retained by the 2024 Census place boundary"
    ),
    color = "Business\nstars",
    caption = paste(
      "Yelp snapshot business stars; Bayesian ratings have not yet been calculated.",
      paste(
        nrow(strict_geography_exclusions),
        "restaurants outside New Orleans excluded from the active analysis."
      ),
      sep = "\n"
    )
  ) +
  theme_minimal(base_size = 12)

ggsave(
  "figures/european_restaurants_strict_new_orleans.png",
  plot = strict_new_orleans_map,
  width = 10,
  height = 7.5,
  dpi = 160,
  bg = "white"
)

# Zero mismatches in the retained subset result from excluding other places;
# the source-city/coordinate disagreements remain in the excluded records.
print(strict_geography_comparison, width = Inf)
print(
  as_tibble(strict_geography_exclusions |>
    select(business_id, business_name, city, place_name)),
  n = Inf, width = Inf
)

# Step 6: compare five geographic systems for the same accepted cohort.
# Number of areas and min/max counts refer to areas with >= 1 restaurant.
# Empty areas and the complete per-area results are retained separately.
geographic_inputs <- read_geographic_inputs()

# The City publishes current block-group geometry in its MVA 2023 layer.
# Its 441 features have 440 distinct 12-character Census block-group GEOIDs.
# Merge parts of the same block group, then dissolve by parent tract GEOID.
city_block_group_parts <- geographic_inputs$layers$block_group |>
  sf::st_transform(26982) |>
  select(GEOID)
stopifnot(
  all(grepl("^22071[0-9]{7}$", city_block_group_parts$GEOID)),
  all(sf::st_is_valid(city_block_group_parts))
)
city_block_group_part_counts <- city_block_group_parts |>
  sf::st_drop_geometry() |>
  count(GEOID, name = "source_features")
city_block_groups <- city_block_group_parts |>
  group_by(GEOID) |>
  summarise(.groups = "drop")
city_tracts <- city_block_groups |>
  mutate(GEOID = substr(GEOID, 1, 11)) |>
  group_by(GEOID) |>
  summarise(.groups = "drop")
geographic_layers <- geographic_inputs$layers
geographic_layers$block_group <- city_block_groups
geographic_layers$tract <- city_tracts

geography_specifications <- tibble(
  key = c("zcta", "tract", "block_group", "nsa", "ward"),
  geographic_system = c(
    "ZCTAs", "Census tracts", "Census block groups",
    "Neighborhood Statistical Areas", "Wards"
  ),
  id_field = c("ZCTA5CE10", "GEOID", "GEOID", "NEIGH_ID", "WARD"),
  name_field = c("ZCTA5CE10", "GEOID", "GEOID", "GNOCDC_LAB", "WARD"),
  source_key = c("zcta", "block_group", "block_group", "nsa", "ward"),
  derivation = c(
    "City layer as provided",
    "City block-group geometry dissolved by 11-character parent tract GEOID",
    "City features sharing a 12-character block-group GEOID dissolved together",
    "City layer as provided", "City layer as provided"
  )
)
geography_source_audit <- geography_specifications |>
  transmute(
    geographic_system, source_key,
    source_url = vapply(source_key, function(key) {
      geographic_inputs$sources[[key]]$url
    }, character(1)),
    provider = "City of New Orleans GIS", derivation
  )
stopifnot(all(grepl("^https://maps[.]nola[.]gov/", geography_source_audit$source_url)))

# EPSG:26982 is NAD83 / Louisiana South in metres. Rebuild points from
# longitude/latitude so the assignment does not depend on saved point geometry.
geography_points <- analysis_restaurants |>
  sf::st_drop_geometry() |>
  select(
    business_id, business_name, address, city, state, postal_code,
    longitude, latitude, business_stars
  ) |>
  sf::st_as_sf(
    coords = c("longitude", "latitude"), crs = 4326, remove = FALSE
  ) |>
  sf::st_transform(26982)
city_geometry <- sf::st_geometry(sf::st_transform(new_orleans_boundary, 26982))

comparison_rows <- assignment_rows <- area_rows <- quality_rows <- list()
geography_boundaries <- geography_manual_checks <- list()
geometry_repairs <- tibble(
  geographic_system = character(), area_id = character(),
  validity_reason = character()
)

for (i in seq_len(nrow(geography_specifications))) {
  specification <- geography_specifications[i, ]
  key <- specification$key
  label <- specification$geographic_system
  layer <- geographic_layers[[key]] |>
    sf::st_transform(26982) |>
    transmute(
      area_id = as.character(.data[[specification$id_field]]),
      area_name = as.character(.data[[specification$name_field]])
    )
  if (key == "ward") layer$area_name <- paste("Ward", layer$area_name)
  if (key == "tract") layer$area_name <- paste("Tract", layer$area_id)
  if (key == "block_group") layer$area_name <- paste("Block group", layer$area_id)
  stopifnot(
    !anyNA(layer$area_id), all(layer$area_id != ""),
    !anyDuplicated(layer$area_id)
  )

  invalid <- !sf::st_is_valid(layer)
  if (any(invalid)) {
    geometry_repairs <- bind_rows(
      geometry_repairs,
      tibble(
        geographic_system = label, area_id = layer$area_id[invalid],
        validity_reason = sf::st_is_valid(layer[invalid, ], reason = TRUE)
      )
    )
    sf::st_geometry(layer)[invalid] <- sf::st_geometry(
      sf::st_make_valid(layer[invalid, ])
    )
  }
  stopifnot(all(sf::st_is_valid(layer)))

  # Clip working polygons to the accepted city. Keep any positive-area
  # overlap, including small border fragments; preserve the official raw input.
  full_layer <- layer
  layer <- suppressWarnings(sf::st_intersection(layer, city_geometry))
  layer <- layer[!sf::st_is_empty(layer) & sf::st_dimension(layer) == 2L, ]
  layer <- layer[as.numeric(sf::st_area(layer)) > 0, ]
  stopifnot(!anyDuplicated(layer$area_id), all(sf::st_is_valid(layer)))

  hits <- sf::st_within(geography_points, layer)
  if (any(lengths(hits) > 1L)) {
    stop(paste(
      "Multiple geographic assignments in", label, "for business IDs:",
      paste(geography_points$business_id[lengths(hits) > 1L], collapse = ", ")
    ))
  }
  joined <- sf::st_join(
    geography_points, layer, join = sf::st_within, left = TRUE
  ) |>
    sf::st_drop_geometry() |>
    mutate(
      geographic_system = label,
      polygon_matches = lengths(hits),
      assignment_status = if_else(is.na(area_id), "Unmatched", "Assigned")
    )
  stopifnot(
    nrow(joined) == nrow(analysis_restaurants),
    identical(joined$business_id, analysis_restaurants$business_id)
  )

  # Check that clipping changes no restaurant's assignment.
  full_hits <- sf::st_within(geography_points, full_layer)
  stopifnot(all(lengths(full_hits) <= 1L))
  full_ids <- vapply(full_hits, function(j) {
    if (length(j) == 1L) full_layer$area_id[j] else NA_character_
  }, character(1))
  stopifnot(identical(joined$area_id, full_ids))

  occupied <- joined |>
    filter(!is.na(area_id)) |>
    group_by(area_id) |>
    summarise(
      restaurants = n_distinct(business_id),
      average_business_stars = mean(business_stars),
      median_business_stars = median(business_stars),
      .groups = "drop"
    )
  all_areas <- layer |>
    sf::st_drop_geometry() |>
    left_join(occupied, by = "area_id") |>
    mutate(
      restaurants = coalesce(restaurants, 0L),
      geographic_system = label,
      one_to_four_restaurants = restaurants >= 1L & restaurants <= 4L
    ) |>
    arrange(desc(restaurants), area_id)

  comparison_rows[[key]] <- tibble(
    geographic_system = label,
    number_of_areas = nrow(occupied),
    restaurants_assigned = sum(!is.na(joined$area_id)),
    unmatched_restaurants = sum(is.na(joined$area_id)),
    smallest_area_count = if (nrow(occupied)) min(occupied$restaurants) else NA_integer_,
    largest_area_count = if (nrow(occupied)) max(occupied$restaurants) else NA_integer_
  )
  quality_rows[[key]] <- tibble(
    geographic_system = label,
    downloaded_source_features = nrow(
      geographic_inputs$layers[[specification$source_key]]
    ),
    prepared_features = nrow(geographic_layers[[key]]),
    city_overlapping_areas = nrow(all_areas),
    occupied_areas = nrow(occupied),
    empty_areas = sum(all_areas$restaurants == 0L),
    areas_with_one_to_four_restaurants = sum(all_areas$one_to_four_restaurants),
    unmatched_restaurants = sum(is.na(joined$area_id)),
    multiple_polygon_matches = sum(lengths(hits) > 1L),
    invalid_geometries_repaired = sum(invalid),
    assignment_changes_after_clipping = sum(joined$area_id != full_ids, na.rm = TRUE)
  )
  assignment_rows[[key]] <- joined
  area_rows[[key]] <- all_areas
  geography_boundaries[[key]] <- layer
  geography_manual_checks[[key]] <- joined |>
    select(
      business_name, address, city, state, postal_code, latitude, longitude,
      area_name, area_id, polygon_matches, assignment_status, business_id,
      geographic_system
    ) |>
    mutate(source_url = geography_source_audit$source_url[i]) |>
    arrange(business_name, address, business_id)
}

geographic_comparison <- bind_rows(comparison_rows)
restaurant_geographic_assignments <- bind_rows(assignment_rows)
geographic_area_summary <- bind_rows(area_rows)
geography_quality_checks <- bind_rows(quality_rows)
geography_check_summary <- geography_quality_checks |>
  transmute(
    geographic_system, restaurants_checked = nrow(analysis_restaurants),
    restaurants_assigned = nrow(analysis_restaurants) - unmatched_restaurants,
    unmatched_restaurants, multiple_polygon_matches
  ) |>
  left_join(geography_source_audit, by = "geographic_system")

# Preserve the earlier Census-sourced results as a validation reference.
# A fresh project can run with only the City inputs and no reference archive.
reference_file <- "data/new_orleans/geographic_analysis_census_reference.rds"
geography_source_changes <- tibble(
  geographic_system = character(), business_id = character(),
  business_name = character(), address = character(), postal_code = character(),
  previous_area_id = character(), area_id = character(),
  previous_area_name = character(), area_name = character()
)
if (file.exists(reference_file)) {
  reference_assignments <- readRDS(reference_file)$assignments |>
    select(
      geographic_system, business_id,
      previous_area_id = area_id, previous_area_name = area_name
    )
  geography_source_changes <- restaurant_geographic_assignments |>
    left_join(reference_assignments, by = c("geographic_system", "business_id")) |>
    filter(is.na(previous_area_id) | is.na(area_id) | area_id != previous_area_id) |>
    select(
      geographic_system, business_id, business_name, address, postal_code,
      previous_area_id, area_id, previous_area_name, area_name
    )
}

zip_label_comparison <- restaurant_geographic_assignments |>
  filter(geographic_system == "ZCTAs") |>
  transmute(
    business_id, business_name, recorded_postal_code = postal_code,
    assigned_zcta = area_name, same_label = postal_code == area_name
  )

stopifnot(
  nrow(geographic_comparison) == 5L,
  nrow(restaurant_geographic_assignments) == 5L * nrow(analysis_restaurants),
  !anyDuplicated(restaurant_geographic_assignments[c("geographic_system", "business_id")]),
  all(
    geographic_comparison$restaurants_assigned +
      geographic_comparison$unmatched_restaurants == nrow(analysis_restaurants)
  )
)

geographic_analysis <- list(
  comparison = geographic_comparison,
  assignments = restaurant_geographic_assignments,
  area_summary = geographic_area_summary,
  quality_checks = geography_quality_checks,
  source_audit = geography_source_audit,
  manual_checks = geography_manual_checks,
  manual_check_summary = geography_check_summary,
  source_changes = geography_source_changes,
  block_group_source_parts = city_block_group_part_counts,
  geometry_repairs = geometry_repairs,
  zip_label_comparison = zip_label_comparison,
  boundaries = geography_boundaries,
  sources = geographic_inputs$sources,
  specifications = geography_specifications,
  counting_rule = paste(
    "Number of areas and smallest/largest counts use occupied areas only.",
    "All positive-area city intersections, including empty areas and small",
    "border fragments, are retained in area_summary and quality_checks."
  ),
  assignment_method = "st_within, EPSG:26982; no nearest-area assignment or snapping",
  rating_measure = "Yelp business_stars; Bayesian and reviewer-adjusted ratings remain pending"
)

saveRDS(
  geographic_comparison, "data/new_orleans/geographic_comparison.rds", compress = "xz"
)
saveRDS(
  geographic_analysis, "data/new_orleans/geographic_analysis.rds", compress = "xz"
)
dir.create("data/new_orleans/geography_checks", showWarnings = FALSE)
for (key in names(geography_manual_checks)) {
  saveRDS(
    geography_manual_checks[[key]],
    file.path("data/new_orleans/geography_checks", paste0(key, ".rds")),
    compress = "xz"
  )
}
saveRDS(
  geography_check_summary,
  "data/new_orleans/geography_checks/summary.rds", compress = "xz"
)

geography_plot_data <- geographic_area_summary |>
  filter(restaurants > 0L) |>
  mutate(
    geographic_system = factor(
      geographic_system, levels = rev(geography_specifications$geographic_system)
    )
  )
geography_comparison_plot <- ggplot(
  geography_plot_data, aes(x = geographic_system, y = restaurants)
) +
  geom_boxplot(outlier.shape = NA, fill = "#D8E6ED", width = 0.55) +
  geom_point(
    position = position_jitter(width = 0.12, height = 0, seed = 6),
    color = "#245D73", alpha = 0.65, size = 1.7
  ) +
  coord_flip() +
  labs(
    title = "Restaurant counts across five geographic systems",
    subtitle = "The same 252 European/Mediterranean restaurants inside New Orleans",
    x = NULL, y = "Selected restaurants per occupied area",
    caption = "Each point represents one occupied area. Empty areas are excluded."
  ) +
  theme_minimal(base_size = 12)
ggsave(
  "figures/geographic_area_counts.png", geography_comparison_plot,
  width = 10, height = 6, dpi = 160, bg = "white"
)
print(geographic_comparison, n = Inf, width = Inf)
print(geography_quality_checks, n = Inf, width = Inf)
print(geometry_repairs, n = Inf, width = Inf)

# Step 7 preparation: center each review on the user's usual score within
# the accepted 252-restaurant group, then keep users with at least 5 distinct
# restaurants reviewed. Count restaurants by the accepted business_id unit.
# Preserve the all-reviewer inputs and original stars/date columns.
minimum_reviewer_restaurants <- 5L
category_reviews <- analysis_reviews |>
  mutate(
    review_date = as.Date(substr(date, 1, 10), format = "%Y-%m-%d"),
    review_year = as.integer(format(review_date, "%Y"))
  )

stopifnot(
  !anyNA(category_reviews$user_id),
  all(category_reviews$user_id != ""),
  !anyNA(category_reviews$stars),
  all(category_reviews$stars %in% 1:5),
  !anyNA(category_reviews$review_date),
  !anyNA(category_reviews$review_year)
)

reviewer_activity <- category_reviews |>
  group_by(user_id) |>
  summarise(reviews_in_selected_categories = n(),
            restaurants_reviewed = n_distinct(business_id), .groups = "drop") |>
  arrange(desc(reviews_in_selected_categories), user_id)

eligible_reviewers <- reviewer_activity |>
  filter(restaurants_reviewed >= minimum_reviewer_restaurants)

# Baselines include every category review by that user, including the review
# being adjusted, as in the instructor's example. They are not Yelp-wide means.
reviewer_baselines <- category_reviews |>
  group_by(user_id) |>
  summarise(
    reviewer_mean = mean(stars),
    reviewer_median = median(stars),
    reviewer_review_count = n(),
    reviewer_restaurant_count = n_distinct(business_id),
    .groups = "drop"
  ) |>
  mutate(
    eligible_reviewer = reviewer_restaurant_count >= minimum_reviewer_restaurants
  )

category_reviews_adjusted <- category_reviews |>
  left_join(
    reviewer_baselines, by = "user_id", relationship = "many-to-one"
  ) |>
  mutate(
    normalized_mean_score = stars - reviewer_mean,
    normalized_median_score = stars - reviewer_median
  )

eligible_adjusted_reviews <- category_reviews_adjusted |>
  semi_join(eligible_reviewers, by = "user_id")

# Each complete user's mean-centered review scores must average to zero,
# allowing a small tolerance for floating-point arithmetic.
user_centering_checks <- category_reviews_adjusted |>
  group_by(user_id) |>
  summarise(
    mean_centered_score = mean(normalized_mean_score),
    .groups = "drop"
  )
expected_eligible_reviews <- category_reviews_adjusted |>
  filter(reviewer_restaurant_count >= minimum_reviewer_restaurants)

stopifnot(
  nrow(category_reviews_adjusted) == nrow(analysis_reviews),
  identical(
    as.data.frame(category_reviews_adjusted[, names(analysis_reviews)]),
    as.data.frame(analysis_reviews)
  ),
  !anyDuplicated(reviewer_baselines$user_id),
  !anyDuplicated(category_reviews_adjusted$review_id),
  !anyDuplicated(eligible_adjusted_reviews$review_id),
  !anyNA(category_reviews_adjusted$reviewer_mean),
  !anyNA(category_reviews_adjusted$normalized_mean_score),
  !anyNA(category_reviews_adjusted$normalized_median_score),
  all(eligible_adjusted_reviews$reviewer_restaurant_count >= minimum_reviewer_restaurants),
  setequal(eligible_adjusted_reviews$user_id, eligible_reviewers$user_id),
  identical(eligible_adjusted_reviews, expected_eligible_reviews),
  max(abs(user_centering_checks$mean_centered_score)) < 1e-12,
  all(abs(category_reviews_adjusted$normalized_mean_score) <= 4)
)

all_restaurant_review_counts <- category_reviews |>
  count(business_id, name = "all_reviewer_reviews")
eligible_restaurant_review_counts <- eligible_adjusted_reviews |>
  group_by(business_id) |>
  summarise(
    eligible_reviewer_reviews = n(),
    eligible_reviewers = n_distinct(user_id), .groups = "drop"
  )
reviewer_filter_coverage <- analysis_restaurants |>
  sf::st_drop_geometry() |>
  select(business_id, business_name, address, postal_code) |>
  left_join(all_restaurant_review_counts, by = "business_id") |>
  left_join(eligible_restaurant_review_counts, by = "business_id") |>
  mutate(
    eligible_reviewer_reviews = coalesce(eligible_reviewer_reviews, 0L),
    eligible_reviewers = coalesce(eligible_reviewers, 0L)
  ) |>
  arrange(business_name, address, business_id)

review_normalization_retention <- tibble(
  reviewer_group = c("All reviewers", "Reviewers of at least 5 distinct selected restaurants"),
  reviewers = c(nrow(reviewer_activity), nrow(eligible_reviewers)),
  reviews = c(nrow(category_reviews), nrow(eligible_adjusted_reviews)),
  restaurants_with_reviews = c(
    n_distinct(category_reviews$business_id),
    n_distinct(eligible_adjusted_reviews$business_id)
  )
) |>
  mutate(
    percentage_of_category_reviews = 100 * reviews / nrow(category_reviews),
    percentage_of_reviewers = 100 * reviewers / nrow(reviewer_activity)
  )

review_normalization_summary <- list(
  minimum_reviewer_restaurants = minimum_reviewer_restaurants,
  eligibility_rule = "At least five distinct business_id values reviewed within the accepted restaurant group",
  baseline_scope = paste(
    "All reviews of the accepted European/Mediterranean restaurants inside",
    "the New Orleans boundary. Eligibility counts distinct restaurants; the user's",
    "mean baseline uses all of that user's individual review records in this group."
  ),
  primary_score = "normalized_mean_score = stars - reviewer_mean",
  secondary_score = "normalized_median_score = stars - reviewer_median",
  retention = review_normalization_retention,
  reviewer_activity = reviewer_activity,
  eligible_reviewers = eligible_reviewers,
  restaurant_coverage = reviewer_filter_coverage,
  restaurants_without_eligible_reviews = reviewer_filter_coverage |>
    filter(eligible_reviewer_reviews == 0L),
  checks = tibble(
    original_review_columns_preserved = TRUE,
    duplicate_review_ids = sum(duplicated(category_reviews_adjusted$review_id)),
    missing_mean_normalized_scores = sum(
      is.na(category_reviews_adjusted$normalized_mean_score)
    ),
    ineligible_reviews_in_selected_output = sum(
      eligible_adjusted_reviews$reviewer_restaurant_count < minimum_reviewer_restaurants
    ),
    maximum_absolute_user_centered_mean = max(
      abs(user_centering_checks$mean_centered_score)
    )
  )
)

saveRDS(
  reviewer_baselines, "data/new_orleans/reviewer_baselines.rds", compress = "xz"
)
saveRDS(
  category_reviews_adjusted,
  "data/new_orleans/category_reviews_adjusted.rds", compress = "xz"
)
saveRDS(
  eligible_adjusted_reviews,
  "data/new_orleans/eligible_adjusted_reviews.rds", compress = "xz"
)
saveRDS(
  review_normalization_summary,
  "data/new_orleans/review_normalization_summary.rds", compress = "xz"
)
print(review_normalization_retention, n = Inf, width = Inf)
print(
  as_tibble(review_normalization_summary$restaurants_without_eligible_reviews),
  n = Inf, width = Inf
)

# Complete the Step 4 business-to-review join for the accepted cohort and
# both Step 7 review versions. Each output row remains one individual review.
# Keep coordinates as columns; do not repeat spatial geometry in every review.
restaurant_details <- analysis_restaurants |>
  sf::st_drop_geometry()
stopifnot(
  !anyNA(restaurant_details$business_id),
  all(restaurant_details$business_id != ""),
  !anyDuplicated(restaurant_details$business_id),
  !anyNA(restaurant_details$business_name)
)

join_reviews_with_restaurants <- function(review_table) {
  stopifnot(
    all(c("review_id", "business_id") %in% names(review_table)),
    identical(intersect(names(review_table), names(restaurant_details)), "business_id"),
    !anyNA(review_table$business_id),
    !anyDuplicated(review_table$review_id),
    all(review_table$business_id %in% restaurant_details$business_id)
  )
  joined_reviews <- review_table |>
    left_join(
      restaurant_details, by = "business_id", relationship = "many-to-one"
    ) |>
    relocate(business_name, .after = business_id)
  stopifnot(
    nrow(joined_reviews) == nrow(review_table),
    identical(joined_reviews$review_id, review_table$review_id),
    !anyNA(joined_reviews$business_name)
  )
  joined_reviews
}

reviews_with_restaurants <- join_reviews_with_restaurants(analysis_reviews)
normalized_reviews_with_restaurants <- join_reviews_with_restaurants(
  category_reviews_adjusted
)
eligible_reviews_with_restaurants <- join_reviews_with_restaurants(
  eligible_adjusted_reviews
)

check_review_restaurant_join <- function(before, after, label) {
  original_columns <- as.data.frame(after[, names(before), drop = FALSE])
  original_reviews <- as.data.frame(before)
  expected_restaurants <- as.data.frame(restaurant_details[
    match(before$business_id, restaurant_details$business_id), , drop = FALSE
  ])
  actual_restaurants <- as.data.frame(after[, names(restaurant_details), drop = FALSE])
  rownames(original_columns) <- rownames(original_reviews) <- NULL
  rownames(expected_restaurants) <- rownames(actual_restaurants) <- NULL
  tibble(
    review_table = label,
    reviews_before = nrow(before), reviews_after = nrow(after),
    restaurants = n_distinct(after$business_id),
    unmatched_reviews = sum(!after$business_id %in% restaurant_details$business_id),
    missing_restaurant_names = sum(is.na(after$business_name)),
    duplicate_review_ids = sum(duplicated(after$review_id)),
    original_review_values_preserved = identical(original_columns, original_reviews),
    restaurant_values_matched = identical(actual_restaurants, expected_restaurants)
  )
}

review_restaurant_join_checks <- bind_rows(
  check_review_restaurant_join(
    analysis_reviews, reviews_with_restaurants, "All reviews"
  ),
  check_review_restaurant_join(
    category_reviews_adjusted, normalized_reviews_with_restaurants,
    "All normalized reviews"
  ),
  check_review_restaurant_join(
    eligible_adjusted_reviews, eligible_reviews_with_restaurants,
    "Eligible normalized reviews"
  )
)
stopifnot(
  all(review_restaurant_join_checks$reviews_before ==
    review_restaurant_join_checks$reviews_after),
  all(review_restaurant_join_checks$unmatched_reviews == 0L),
  all(review_restaurant_join_checks$duplicate_review_ids == 0L),
  all(review_restaurant_join_checks$original_review_values_preserved),
  all(review_restaurant_join_checks$restaurant_values_matched)
)

saveRDS(
  reviews_with_restaurants,
  "data/new_orleans/reviews_with_restaurants.rds", compress = "xz"
)
saveRDS(
  normalized_reviews_with_restaurants,
  "data/new_orleans/normalized_reviews_with_restaurants.rds", compress = "xz"
)
saveRDS(
  eligible_reviews_with_restaurants,
  "data/new_orleans/eligible_reviews_with_restaurants.rds", compress = "xz"
)
saveRDS(
  review_restaurant_join_checks,
  "data/new_orleans/review_restaurant_join_checks.rds", compress = "xz"
)
print(review_restaurant_join_checks, n = Inf, width = Inf)

# Step 8: compare restaurants with a weighted-prior Bayesian rating.
# Actual review records supply every mean and count. Business metadata's
# rounded stars and review_count are retained only as descriptive fields.
all_reviewer_summary <- reviews_with_restaurants |>
  group_by(business_id) |>
  summarise(
    all_reviews = n(),
    mean_stars_all = mean(stars),
    median_stars_all = median(stars),
    .groups = "drop"
  )

eligible_reviewer_summary <- eligible_reviews_with_restaurants |>
  group_by(business_id) |>
  summarise(
    eligible_reviews = n(),
    eligible_reviewers = n_distinct(user_id),
    mean_stars_eligible = mean(stars),
    median_stars_eligible = median(stars),
    mean_normalized_eligible = mean(normalized_mean_score),
    median_normalized_eligible = median(normalized_mean_score),
    .groups = "drop"
  )

# Use eligible-reviewer mean-centered deviations for the primary ranking.
# Retain all-reviewer and eligible-reviewer raw stars as comparisons. Use the
# arithmetic mean of review counts across all accepted restaurants for m.
# Keep the unrounded mean: an effective prior count can be fractional.
mean_restaurant_reviews <- mean(all_reviewer_summary$all_reviews)
bayesian_prior_strength <- mean_restaurant_reviews
all_reviewer_prior_mean <- mean(reviews_with_restaurants$stars)
eligible_reviewer_prior_mean <- mean(eligible_reviews_with_restaurants$stars)
stopifnot(
  bayesian_prior_strength > 0,
  abs(mean(eligible_reviews_with_restaurants$normalized_mean_score)) < 1e-12
)

# Each complete eligible user's mean-centered scores sum to zero, so zero
# is the appropriate prior center on the normalized deviation scale.
# Keep m the same across methods to make the comparisons easier to interpret.
bayesian_parameters <- tibble(
  method = c("all_reviewers", "eligible_raw", "eligible_normalized"),
  input_score = c("stars", "stars", "stars - reviewer_mean"),
  score_units = c("stars (1-5)", "stars (1-5)", "reviewer-centered deviation"),
  review_records = c(nrow(reviews_with_restaurants),
                    nrow(eligible_reviews_with_restaurants),
                    nrow(eligible_reviews_with_restaurants)),
  restaurants_with_scores = c(nrow(all_reviewer_summary),
                             nrow(eligible_reviewer_summary),
                             nrow(eligible_reviewer_summary)),
  prior_mean = c(all_reviewer_prior_mean, eligible_reviewer_prior_mean, 0),
  prior_strength = bayesian_prior_strength
)

bayesian_score_inputs <- bind_rows(
  all_reviewer_summary |>
    transmute(business_id, method = "all_reviewers",
              review_count = all_reviews, mean_input_score = mean_stars_all),
  eligible_reviewer_summary |>
    transmute(business_id, method = "eligible_raw",
              review_count = eligible_reviews, mean_input_score = mean_stars_eligible),
  eligible_reviewer_summary |>
    transmute(business_id, method = "eligible_normalized",
              review_count = eligible_reviews,
              mean_input_score = mean_normalized_eligible)
) |>
  left_join(bayesian_parameters, by = "method", relationship = "many-to-one")

bayesian_scores <- bayesian_score_inputs |>
  mutate(
    observed_weight = review_count / (review_count + prior_strength),
    bayesian_score = (review_count * mean_input_score +
                        prior_strength * prior_mean) /
      (review_count + prior_strength)
  ) |>
  group_by(method) |>
  mutate(score_rank = min_rank(desc(bayesian_score))) |>
  ungroup() |>
  arrange(method, desc(bayesian_score), desc(review_count), business_id)

# One row per restaurant, with missing eligible scores left as NA.
# Rank changes use the common 250-restaurant population; positive means up.
restaurant_bayesian_comparison <- restaurant_details |>
  as_tibble() |>
  left_join(all_reviewer_summary, by = "business_id", relationship = "one-to-one") |>
  left_join(eligible_reviewer_summary, by = "business_id", relationship = "one-to-one") |>
  left_join(
    bayesian_scores |>
      select(business_id, method, bayesian_score, score_rank) |>
      pivot_wider(names_from = method, values_from = c(bayesian_score, score_rank)),
    by = "business_id", relationship = "one-to-one"
  ) |>
  mutate(
    eligible_reviews = coalesce(eligible_reviews, 0L),
    eligible_reviewers = coalesce(eligible_reviewers, 0L),
    all_reviewer_rank_common = min_rank(
      if_else(eligible_reviews > 0L, -bayesian_score_all_reviewers, NA_real_)
    ),
    rank_change_filtering = all_reviewer_rank_common - score_rank_eligible_raw,
    rank_change_normalization = score_rank_eligible_raw - score_rank_eligible_normalized,
    primary_rank = score_rank_eligible_normalized,
    primary_score = bayesian_score_eligible_normalized
  ) |>
  arrange(primary_rank, desc(eligible_reviews), business_id)

# Halve and double m, keeping the cohort, score inputs, and prior centers fixed.
bayesian_sensitivity_scores <- bind_rows(lapply(c(0.5, 1, 2), function(factor) {
  bayesian_score_inputs |>
    mutate(
      prior_strength = bayesian_prior_strength * factor,
      bayesian_score = (review_count * mean_input_score +
                          prior_strength * prior_mean) /
        (review_count + prior_strength)
    )
})) |>
  group_by(method, prior_strength) |>
  mutate(score_rank = min_rank(desc(bayesian_score))) |>
  ungroup() |>
  left_join(restaurant_details |> select(business_id, business_name),
            by = "business_id", relationship = "many-to-one") |>
  arrange(method, prior_strength, score_rank, desc(review_count), business_id)

baseline_top_ids <- split(
  bayesian_scores$business_id[bayesian_scores$score_rank <= 10L],
  bayesian_scores$method[bayesian_scores$score_rank <= 10L]
)
bayesian_sensitivity_summary <- bayesian_sensitivity_scores |>
  group_by(method, prior_strength) |>
  summarise(
    leader = first(business_name),
    leader_score = first(bayesian_score),
    top10_restaurants = sum(score_rank <= 10L),
    top10_shared_with_baseline = sum(
      business_id[score_rank <= 10L] %in% baseline_top_ids[[first(method)]]
    ),
    .groups = "drop"
  )

bayesian_checks <- tibble(
  check = c("One row for every accepted restaurant",
            "All original reviews represented in restaurant counts",
            "All eligible reviews represented in restaurant counts",
            "No duplicated restaurant IDs",
            "Bayesian scores lie between input means and prior centers",
            "Only the two zero-eligible-review restaurants lack adjusted scores",
            "Raw star comparisons stay on 1-5; primary deviations stay on -4 to 4"),
  passed = c(
    nrow(restaurant_bayesian_comparison) == nrow(restaurant_details) &&
      setequal(restaurant_bayesian_comparison$business_id, restaurant_details$business_id),
    sum(restaurant_bayesian_comparison$all_reviews) == nrow(reviews_with_restaurants),
    sum(restaurant_bayesian_comparison$eligible_reviews) == nrow(eligible_reviews_with_restaurants),
    !anyDuplicated(restaurant_bayesian_comparison$business_id),
    all(bayesian_scores$bayesian_score >=
          pmin(bayesian_scores$mean_input_score, bayesian_scores$prior_mean) - 1e-12 &
          bayesian_scores$bayesian_score <=
          pmax(bayesian_scores$mean_input_score, bayesian_scores$prior_mean) + 1e-12),
    all(is.na(restaurant_bayesian_comparison$bayesian_score_eligible_normalized) ==
          (restaurant_bayesian_comparison$eligible_reviews == 0L)) &&
      sum(restaurant_bayesian_comparison$eligible_reviews == 0L) == 2L,
    all(bayesian_scores$bayesian_score[bayesian_scores$method != "eligible_normalized"] >= 1 &
          bayesian_scores$bayesian_score[bayesian_scores$method != "eligible_normalized"] <= 5) &&
      all(abs(bayesian_scores$bayesian_score[bayesian_scores$method == "eligible_normalized"]) <= 4)
  )
)
stopifnot(all(bayesian_checks$passed))

bayesian_restaurant_analysis <- list(
  primary_method = "eligible_normalized",
  formula = "B_i = (n_i * s_i + m * C) / (n_i + m)",
  mean_restaurant_reviews = mean_restaurant_reviews,
  prior_strength_rule = paste(
    "Unrounded arithmetic mean of all-reviewer review counts across all",
    "accepted restaurants; the same m is used for all three methods."
  ),
  parameters = bayesian_parameters,
  scores = bayesian_scores,
  top10 = restaurant_bayesian_comparison |>
    filter(!is.na(score_rank_eligible_normalized), score_rank_eligible_normalized <= 10L) |>
    arrange(score_rank_eligible_normalized, desc(eligible_reviews), business_id),
  sensitivity_scores = bayesian_sensitivity_scores,
  sensitivity_summary = bayesian_sensitivity_summary,
  checks = bayesian_checks,
  ranking_rule = paste(
    "Rank unrounded scores descending; exact ties share the minimum rank.",
    "Show tied rows by review count descending, then business_id.",
    "Include all ties at rank 10; round only displayed values."
  ),
  coverage_rule = paste(
    "No additional restaurant review minimum. Retain all 252 restaurants.",
    "Zero eligible reviews means missing eligible scores and ranks, not a zero rating.",
    "Rank changes use the common 250-restaurant population; positive means improved rank."
  )
)
saveRDS(restaurant_bayesian_comparison,
        "data/new_orleans/restaurant_bayesian_comparison.rds", compress = "xz")
saveRDS(bayesian_restaurant_analysis,
        "data/new_orleans/bayesian_restaurant_analysis.rds", compress = "xz")

top10_plot_data <- bayesian_restaurant_analysis$top10 |>
  mutate(display_label = factor(paste0(score_rank_eligible_normalized, ". ", business_name),
    levels = rev(paste0(score_rank_eligible_normalized, ". ", business_name))))
bayesian_top10_plot <- ggplot(top10_plot_data, aes(y = display_label)) +
  geom_vline(xintercept = 0, linetype = "dashed", color = "grey65") +
  geom_segment(aes(x = mean_normalized_eligible, xend = bayesian_score_eligible_normalized,
                   yend = display_label), color = "grey65") +
  geom_point(aes(x = mean_normalized_eligible, color = "Review mean"), shape = 1, size = 3) +
  geom_point(aes(x = bayesian_score_eligible_normalized, color = "Bayesian rating"), size = 3) +
  scale_color_manual(values = c("Bayesian rating" = "#156082", "Review mean" = "#A64D00")) +
  labs(title = "Top 10 European/Mediterranean restaurants in New Orleans",
       subtitle = sprintf("Reviewers of at least five distinct selected restaurants; C = 0; m = %.3f",
                          bayesian_prior_strength),
       x = "Reviewer-centered deviation", y = NULL, color = NULL,
       caption = "Ordered by unrounded Bayesian rating. Historical Yelp dataset snapshot.") +
  theme_minimal(base_size = 12) + theme(legend.position = "bottom")
ggsave("figures/bayesian_top10_restaurants.png", bayesian_top10_plot,
       width = 11, height = 6, dpi = 160, bg = "white")

reviewer_comparison_plot <- restaurant_bayesian_comparison |>
  filter(eligible_reviews > 0L) |>
  ggplot(aes(x = bayesian_score_eligible_raw,
             y = bayesian_score_eligible_normalized)) +
  geom_hline(yintercept = 0, color = "grey70") +
  geom_point(aes(size = eligible_reviews), alpha = 0.60, color = "#156082") +
  geom_text(aes(label = if_else(score_rank_eligible_normalized <= 3L |
                                 score_rank_all_reviewers == 1L,
                               business_name, "")),
            check_overlap = TRUE, hjust = 1, nudge_x = -0.01,
            nudge_y = 0.014, size = 3.2) +
  labs(title = "Restaurant comparisons before and after reviewer normalization",
       subtitle = sprintf("Same %s eligible reviews, %d restaurants, and prior strength of %.3f",
         format(nrow(eligible_reviews_with_restaurants), big.mark = ","),
         nrow(eligible_reviewer_summary), bayesian_prior_strength),
       x = "Bayesian stars from eligible reviewers (1-5 scale)",
       y = "Bayesian reviewer-centered deviation", size = "Eligible reviews",
       caption = "Positive deviations exceed reviewers' usual scores. Two restaurants have no eligible reviews.") +
  theme_minimal(base_size = 12)
ggsave("figures/restaurant_reviewer_comparison.png", reviewer_comparison_plot,
       width = 10, height = 6, dpi = 160, bg = "white")

print(bayesian_parameters, width = Inf)
print(bayesian_restaurant_analysis$top10 |>
        select(score_rank_eligible_normalized, business_name, eligible_reviews,
               mean_normalized_eligible, bayesian_score_eligible_normalized), n = Inf)
print(bayesian_sensitivity_summary, n = Inf, width = Inf)

# Step 9: keep the five-system comparison and inspect all available area IDs.
# Focus the descriptive maps on official City NSAs and wards. Restaurant
# categories describe the selected food scene; no resident demographics are inferred.
geographic_area_directory <- geographic_analysis$area_summary |>
  as_tibble() |>
  select(geographic_system, area_id, area_name, restaurants,
         one_to_four_restaurants) |>
  left_join(
    geographic_analysis$specifications |>
      select(geographic_system, area_id_field = id_field),
    by = "geographic_system", relationship = "many-to-one"
  ) |>
  left_join(
    geographic_analysis$source_audit |> select(geographic_system, source_url),
    by = "geographic_system", relationship = "many-to-one"
  ) |>
  relocate(area_id_field, .after = geographic_system) |>
  arrange(match(geographic_system, geographic_comparison$geographic_system), area_id)

focus_geographies <- c("Neighborhood Statistical Areas", "Wards")
focus_areas <- geographic_area_directory |>
  filter(geographic_system %in% focus_geographies)
focus_assignments <- geographic_analysis$assignments |>
  as_tibble() |>
  filter(geographic_system %in% focus_geographies)

# Use every available review year, including the partial final year (2022).
# Dates describe review activity. Snapshot addresses and cuisine labels are
# held fixed, so these are not historical openings, closures, or relocations.
review_year_input <- reviews_with_restaurants |>
  transmute(review_id, business_id,
            review_date = as.Date(substr(date, 1, 10)),
            review_year = as.integer(substr(date, 1, 4)))
review_years <- seq(min(review_year_input$review_year), max(review_year_input$review_year))
year_coverage <- review_year_input |>
  group_by(review_year) |>
  summarise(reviews = n(), reviewed_restaurants = n_distinct(business_id),
            first_review = min(review_date), last_review = max(review_date),
            .groups = "drop") |>
  mutate(partial_final_year = review_year == max(review_years))

annual_rows <- lapply(focus_geographies, function(system) {
  lookup <- focus_assignments |>
    filter(geographic_system == system) |>
    select(business_id, area_id)
  stopifnot(nrow(lookup) == nrow(restaurant_details), !anyDuplicated(lookup$business_id))
  review_year_input |>
    left_join(lookup, by = "business_id", relationship = "many-to-one") |>
    group_by(area_id, review_year) |>
    summarise(reviews = n(), reviewed_restaurants = n_distinct(business_id),
              .groups = "drop") |>
    mutate(geographic_system = system)
})
annual_grid <- bind_rows(lapply(review_years, function(year) {
  focus_areas |>
    select(geographic_system, area_id, area_name) |>
    mutate(review_year = year)
}))
annual_area_activity <- annual_grid |>
  left_join(bind_rows(annual_rows),
            by = c("geographic_system", "area_id", "review_year"),
            relationship = "one-to-one") |>
  mutate(reviews = coalesce(reviews, 0L),
         reviewed_restaurants = coalesce(reviewed_restaurants, 0L)) |>
  left_join(
    year_coverage |>
      transmute(review_year, city_reviews = reviews,
                city_reviewed_restaurants = reviewed_restaurants,
                partial_final_year),
    by = "review_year", relationship = "many-to-one"
  ) |>
  mutate(share_of_reviewed_restaurants = reviewed_restaurants / city_reviewed_restaurants) |>
  arrange(geographic_system, area_id, review_year)

pattern_checks <- bind_rows(lapply(focus_geographies, function(system) {
  assigned <- focus_assignments |> filter(geographic_system == system)
  counts <- focus_areas |> filter(geographic_system == system)
  annual <- annual_area_activity |> filter(geographic_system == system)
  totals <- annual |> group_by(review_year) |>
    summarise(reviews = sum(reviews), restaurants = sum(reviewed_restaurants),
              .groups = "drop") |> arrange(review_year)
  tibble(
    geographic_system = system,
    restaurants_assigned = n_distinct(assigned$business_id),
    unmatched_restaurants = sum(is.na(assigned$area_id) | assigned$polygon_matches == 0L),
    multiple_polygon_matches = sum(assigned$polygon_matches > 1L),
    count_total_preserved = sum(counts$restaurants) == nrow(restaurant_details),
    annual_review_totals_preserved = identical(totals$reviews, year_coverage$reviews),
    annual_restaurant_totals_preserved = identical(totals$restaurants, year_coverage$reviewed_restaurants),
    complete_area_year_grid = nrow(annual) == nrow(counts) * length(review_years)
  )
}))
stopifnot(
  !anyDuplicated(geographic_area_directory[c("geographic_system", "area_id")]),
  all(pattern_checks$restaurants_assigned == nrow(restaurant_details)),
  all(pattern_checks$unmatched_restaurants == 0L),
  all(pattern_checks$multiple_polygon_matches == 0L),
  all(pattern_checks$count_total_preserved),
  all(pattern_checks$annual_review_totals_preserved),
  all(pattern_checks$annual_restaurant_totals_preserved),
  all(pattern_checks$complete_area_year_grid)
)

geographic_pattern_comparison <- list(
  comparison = geographic_comparison,
  area_directory = geographic_area_directory,
  focus_counts = focus_areas,
  focus_assignments = focus_assignments,
  year_coverage = year_coverage,
  annual_area_activity = annual_area_activity,
  checks = pattern_checks,
  review_period = range(review_year_input$review_date),
  sources = geographic_analysis$source_audit,
  interpretation = paste(
    "Counts describe the fixed 252-restaurant European/Mediterranean Yelp cohort.",
    "Annual activity counts restaurants with at least one review in a year.",
    "All years use snapshot coordinates/categories and fixed official City polygons.",
    "Review dates do not establish opening/closure dates or resident demographic change.",
    "The final review year is partial; early years are sparse.",
    "Compare years within a system; a ward and an NSA have different boundaries.",
    "Each restaurant/review is counted once within each geographic system."
  )
)
saveRDS(geographic_area_directory,
        "data/new_orleans/geographic_area_directory.rds", compress = "xz")
saveRDS(geographic_pattern_comparison,
        "data/new_orleans/geographic_pattern_comparison.rds", compress = "xz")

# Retain every official polygon in the overview, including zero-count areas.
focus_map_data <- bind_rows(lapply(c("nsa", "ward"), function(key) {
  label <- geographic_analysis$specifications$geographic_system[
    geographic_analysis$specifications$key == key]
  geographic_analysis$boundaries[[key]] |>
    left_join(focus_areas |> filter(geographic_system == label) |>
                select(area_id, restaurants),
              by = "area_id", relationship = "one-to-one") |>
    mutate(geographic_system = label)
}))
focus_map_points <- focus_assignments |>
  st_as_sf(coords = c("longitude", "latitude"), crs = 4326, remove = FALSE) |>
  st_transform(st_crs(focus_map_data))
count_map <- ggplot(focus_map_data) +
  geom_sf(aes(fill = restaurants), color = "grey55", linewidth = 0.17) +
  geom_sf(data = focus_map_points, size = 0.45, alpha = 0.55, color = "black") +
  scale_fill_viridis_c(option = "C", limits = c(0, max(focus_areas$restaurants)),
                       name = "Selected\nrestaurants") +
  facet_wrap(~geographic_system, nrow = 1) +
  labs(title = "European/Mediterranean restaurant distribution",
       subtitle = "Official City NSA and ward polygons; 252 restaurants in the historical Yelp cohort",
       caption = "Counts include open and closed snapshot businesses. Empty areas have zero selected restaurants.") +
  coord_sf(datum = NA) + theme_void(base_size = 12) +
  theme(strip.text = element_text(face = "bold"), legend.position = "bottom",
        plot.caption = element_text(hjust = 0))
ggsave("figures/nsa_ward_restaurant_counts_map.png", count_map,
       width = 13, height = 5.8, dpi = 160, bg = "white")

# The detail view uses the same official polygons and counts, with a closer viewport.
point_extent <- st_bbox(focus_map_points)
count_map_detail <- count_map +
  geom_sf_text(aes(label = area_id, color = restaurants <= 20L),
               check_overlap = TRUE, size = 2.6,
               fun.geometry = st_point_on_surface) +
  scale_color_manual(values = c("TRUE" = "white", "FALSE" = "grey10"), guide = "none") +
  coord_sf(xlim = c(point_extent['xmin'] - 1300, point_extent['xmax'] + 1300),
           ylim = c(point_extent['ymin'] - 1300, point_extent['ymax'] + 1300),
           datum = NA, expand = FALSE) +
  labs(title = "Restaurant distribution: detail of the restaurant footprint",
       caption = "Official polygons and counts are unchanged; the viewport is zoomed. Labels show City area IDs.")
ggsave("figures/nsa_ward_restaurant_counts_detail.png", count_map_detail,
       width = 13, height = 6, dpi = 160, bg = "white")

# Keep the time chart simple: three largest snapshot groups in each system.
# Every area and all 18 available years remain in the saved activity table.
trend_areas <- focus_areas |> filter(restaurants > 0L) |>
  group_by(geographic_system) |>
  arrange(desc(restaurants), area_id, .by_group = TRUE) |>
  slice_head(n = 3) |> ungroup() |>
  mutate(series = paste(area_id, str_to_title(area_name), sep = ": "))
trend_data <- annual_area_activity |>
  inner_join(trend_areas |> select(geographic_system, area_id, series),
             by = c("geographic_system", "area_id"), relationship = "many-to-one")
review_activity_plot <- ggplot(
  trend_data, aes(x = review_year, y = reviewed_restaurants, color = series)
) +
  geom_vline(xintercept = max(review_years) - 0.5, linetype = "dashed", color = "grey60") +
  geom_line(linewidth = 0.8) + geom_point(size = 1.5) +
  facet_wrap(~geographic_system, nrow = 1) +
  scale_x_continuous(breaks = c(2005, 2010, 2015, 2020, 2022)) +
  scale_color_viridis_d(option = "D", end = 0.85) +
  labs(title = "Restaurant review presence across every available year",
       subtitle = "Three areas with the most selected restaurants per system; all reviewers",
       x = "Review year", y = "Selected restaurants with at least one review", color = NULL,
       caption = paste(
         "2022 ends January 19; early years are sparse. Review presence reflects Yelp activity and coverage.",
         "Addresses, cuisine labels, and area boundaries are held fixed; this does not measure openings or resident population.",
         sep = "\n"
       )) +
  theme_minimal(base_size = 12) + theme(legend.position = "bottom") +
  guides(color = guide_legend(ncol = 2))
ggsave("figures/nsa_ward_review_activity_by_year.png", review_activity_plot,
       width = 12, height = 7, dpi = 160, bg = "white")

print(geographic_pattern_comparison$comparison, n = Inf, width = Inf)
print(pattern_checks, n = Inf, width = Inf)

# Step 10: verify the flagged source IDs and average restaurant Bayesian
# ratings within each NSA/ward. The counting unit remains business_id.
# Different IDs establish separate Yelp records, not necessarily separate venues.
flagged_id_pairs <- list(
  "Broussard's" = c("neWdmzHgbpqSx62jynDd7A", "Trbe4JX-oLHrrVVPcv0wog"),
  "Meauxbar" = c("9VFNF9_29_X8NDYufitd2Q", "d5IbvRTwnvmaHg_wiq0XrQ"),
  "Tommy G's" = c("SxUvdfeXpoPbJ9mjpU1cag", "EB69_8Q9xlG3RdzQWOKAjA")
)
listing_id_audit <- bind_rows(lapply(names(flagged_id_pairs), function(label) {
  ids <- flagged_id_pairs[[label]]
  stopifnot(all(ids %in% restaurant_details$business_id))
  first_reviews <- reviews_with_restaurants$review_id[
    reviews_with_restaurants$business_id == ids[1]]
  second_reviews <- reviews_with_restaurants$review_id[
    reviews_with_restaurants$business_id == ids[2]]
  tibble(pair = label, first_business_id = ids[1], second_business_id = ids[2],
         ids_are_distinct = ids[1] != ids[2],
         first_reviews = length(first_reviews), second_reviews = length(second_reviews),
         shared_review_ids = length(intersect(first_reviews, second_reviews)))
}))
stopifnot(!anyDuplicated(restaurant_details$business_id),
          !anyDuplicated(restaurant_bayesian_comparison$business_id),
          all(listing_id_audit$ids_are_distinct),
          all(listing_id_audit$shared_review_ids == 0L))

area_rating_contributions <- focus_assignments |>
  select(geographic_system, area_id, area_name, business_id) |>
  left_join(
    restaurant_bayesian_comparison |>
      select(business_id, business_name, all_reviews, eligible_reviews,
             bayesian_score_all_reviewers, bayesian_score_eligible_raw,
             bayesian_score_eligible_normalized),
    by = "business_id", relationship = "many-to-one"
  )
stopifnot(nrow(area_rating_contributions) == 2L * nrow(restaurant_details),
          !anyDuplicated(area_rating_contributions[c("geographic_system", "business_id")]),
          !anyNA(area_rating_contributions$bayesian_score_all_reviewers))

area_mean_or_na <- function(scores) {
  if (all(is.na(scores))) NA_real_ else mean(scores, na.rm = TRUE)
}
observed_area_ratings <- area_rating_contributions |>
  group_by(geographic_system, area_id) |>
  summarise(
    rated_restaurants_all = n_distinct(business_id),
    rated_restaurants_eligible = sum(!is.na(bayesian_score_eligible_normalized)),
    all_reviews = sum(all_reviews), eligible_reviews = sum(eligible_reviews),
    mean_bayesian_stars = mean(bayesian_score_all_reviewers),
    mean_bayesian_stars_eligible = area_mean_or_na(bayesian_score_eligible_raw),
    mean_bayesian_normalized = area_mean_or_na(bayesian_score_eligible_normalized),
    .groups = "drop"
  )
nsa_ward_bayesian_ratings <- focus_areas |>
  left_join(observed_area_ratings, by = c("geographic_system", "area_id"),
            relationship = "one-to-one") |>
  mutate(across(c(rated_restaurants_all, rated_restaurants_eligible,
                  all_reviews, eligible_reviews), ~coalesce(.x, 0L))) |>
  group_by(geographic_system) |>
  mutate(area_rank_all = min_rank(desc(mean_bayesian_stars)),
         area_rank_eligible_raw = min_rank(desc(mean_bayesian_stars_eligible)),
         area_rank_normalized = min_rank(desc(mean_bayesian_normalized)),
         primary_area_rank = area_rank_normalized,
         primary_area_score = mean_bayesian_normalized) |>
  ungroup() |>
  arrange(geographic_system, primary_area_rank, area_id)

area_rating_checks <- bind_rows(lapply(focus_geographies, function(system) {
  contributions <- area_rating_contributions |>
    filter(geographic_system == system)
  areas <- nsa_ward_bayesian_ratings |> filter(geographic_system == system)
  tibble(
    geographic_system = system,
    business_ids = n_distinct(contributions$business_id),
    duplicate_business_ids = sum(duplicated(contributions$business_id)),
    missing_primary_scores = sum(is.na(contributions$bayesian_score_eligible_normalized)),
    missing_primary_scores_match = all(is.na(contributions$bayesian_score_eligible_normalized) ==
                                        (contributions$eligible_reviews == 0L)),
    primary_scored_restaurants = sum(!is.na(contributions$bayesian_score_eligible_normalized)),
    count_total_preserved = sum(areas$rated_restaurants_all) == nrow(restaurant_details),
    review_total_preserved = sum(areas$all_reviews) == nrow(reviews_with_restaurants),
    eligible_total_preserved = sum(areas$eligible_reviews) == nrow(eligible_reviews_with_restaurants),
    area_counts_match = all(areas$restaurants == areas$rated_restaurants_all),
    empty_areas_unrated = all(is.na(areas$mean_bayesian_normalized) ==
                               (areas$rated_restaurants_eligible == 0L))
  )
}))
stopifnot(all(area_rating_checks$business_ids == nrow(restaurant_details)),
          all(area_rating_checks$duplicate_business_ids == 0L),
          all(area_rating_checks$missing_primary_scores_match),
          all(area_rating_checks$primary_scored_restaurants == nrow(eligible_reviewer_summary)),
          all(area_rating_checks$count_total_preserved),
          all(area_rating_checks$review_total_preserved),
          all(area_rating_checks$eligible_total_preserved),
          all(area_rating_checks$area_counts_match),
          all(area_rating_checks$empty_areas_unrated))

nsa_ward_bayesian_analysis <- list(
  primary_method = "eligible_normalized",
  primary_area_column = "mean_bayesian_normalized",
  area_ratings = nsa_ward_bayesian_ratings,
  contributions = area_rating_contributions,
  listing_id_audit = listing_id_audit,
  parameters = bayesian_restaurant_analysis$parameters,
  checks = area_rating_checks,
  area_formula = "Area mean = sum of restaurant Bayesian scores / contributing business IDs",
  counting_unit = paste(
    "One unique Yelp business_id per area within each system; flagged IDs remain separate.",
    "Distinct IDs verify separate records but do not resolve physical-restaurant identity."
  ),
  weighting = paste(
    "Equal weight per business_id. Review counts already affect the restaurant Bayesian scores.",
    "No additional area-level shrinkage or review-count weighting is applied.",
    "Keep empty areas unranked with NA means; eligible means use only nonmissing eligible scores.",
    "All occupied areas are retained, with one-to-four-restaurant groups flagged."
  )
)
saveRDS(nsa_ward_bayesian_ratings,
        "data/new_orleans/nsa_ward_bayesian_ratings.rds", compress = "xz")
saveRDS(nsa_ward_bayesian_analysis,
        "data/new_orleans/nsa_ward_bayesian_analysis.rds", compress = "xz")

area_rating_map_data <- focus_map_data |>
  select(geographic_system, area_id, area_name) |>
  left_join(nsa_ward_bayesian_ratings |>
              select(geographic_system, area_id, restaurants, mean_bayesian_normalized),
            by = c("geographic_system", "area_id"), relationship = "one-to-one")
rating_limits <- range(area_rating_map_data$mean_bayesian_normalized, na.rm = TRUE)
area_bayesian_map <- ggplot(area_rating_map_data) +
  geom_sf(aes(fill = mean_bayesian_normalized), color = "grey55", linewidth = 0.2) +
  scale_fill_viridis_c(option = "C", limits = rating_limits,
                       na.value = "grey90", name = "Mean Bayesian normalized score",
                       guide = guide_colorbar(barwidth = grid::unit(85, "mm"),
                                              barheight = grid::unit(5, "mm"),
                                              title.position = "top")) +
  facet_wrap(~geographic_system, nrow = 1) +
  coord_sf(xlim = c(point_extent['xmin'] - 1300, point_extent['xmax'] + 1300),
           ylim = c(point_extent['ymin'] - 1300, point_extent['ymax'] + 1300),
           datum = NA, expand = FALSE) +
  labs(title = "Mean normalized restaurant Bayesian ratings by official area",
       subtitle = "Qualified reviewers only; each scored business ID contributes once",
       caption = paste(
         "Official City polygons; view zoomed to the restaurant footprint. Grey areas have no eligible restaurant scores.",
         "Area counts accompany the tables; some NSA means are based on one business ID.", sep = "\n")) +
  theme_void(base_size = 12) +
  theme(strip.text = element_text(face = "bold"), legend.position = "bottom",
        plot.caption = element_text(hjust = 0))
ggsave("figures/nsa_ward_mean_bayesian_ratings.png", area_bayesian_map,
       width = 13, height = 6, dpi = 160, bg = "white")
print(listing_id_audit, n = Inf, width = Inf)
print(area_rating_checks, n = Inf, width = Inf)

# Step 11: make eligible-reviewer normalized Bayesian ratings primary, while
# retaining both raw-star comparisons. Eligibility counts distinct business IDs.
comparison_reviewer_activity <- reviews_with_restaurants |>
  group_by(user_id) |>
  summarise(reviews_in_selected_group = n(),
            restaurants_reviewed = n_distinct(business_id), .groups = "drop")
comparison_eligible_users <- comparison_reviewer_activity |>
  filter(restaurants_reviewed >= minimum_reviewer_restaurants)
comparison_eligible_reviews <- reviews_with_restaurants |>
  semi_join(comparison_eligible_users, by = "user_id")
stopifnot(identical(comparison_eligible_reviews$review_id,
                    eligible_reviews_with_restaurants$review_id))

reviewer_threshold_restaurant_comparison <- restaurant_bayesian_comparison |>
  transmute(
    business_id, business_name, address, all_reviews, eligible_reviews,
    mean_stars_all, mean_stars_eligible,
    bayesian_all_reviewers = bayesian_score_all_reviewers,
    bayesian_eligible_reviewers = bayesian_score_eligible_raw,
    mean_normalized_eligible,
    bayesian_normalized = bayesian_score_eligible_normalized
  ) |>
  mutate(
    rank_normalized = min_rank(desc(bayesian_normalized)),
    primary_score = bayesian_normalized,
    primary_rank = rank_normalized,
    rank_all_reviewers = min_rank(desc(bayesian_all_reviewers)),
    rank_eligible_reviewers = min_rank(desc(bayesian_eligible_reviewers)),
    all_reviewer_rank_common = min_rank(
      if_else(eligible_reviews > 0L, -bayesian_all_reviewers, NA_real_)),
    rank_change_common = all_reviewer_rank_common - rank_eligible_reviewers,
    rank_change_normalization = rank_eligible_reviewers - rank_normalized,
    rank_change_primary = all_reviewer_rank_common - rank_normalized,
    score_change_stars = bayesian_eligible_reviewers - bayesian_all_reviewers,
    eligible_score_status = if_else(eligible_reviews > 0L,
      "Primary normalized score available", "No eligible reviews; unranked")
  ) |>
  relocate(primary_rank, primary_score, rank_normalized,
           rank_all_reviewers, rank_eligible_reviewers, .after = address) |>
  arrange(primary_rank, desc(eligible_reviews), business_id)

eligible_counts_check <- comparison_eligible_reviews |>
  count(business_id, name = "rebuilt_eligible_reviews")
reviewer_count_check <- reviewer_threshold_restaurant_comparison |>
  select(business_id, eligible_reviews) |>
  left_join(eligible_counts_check, by = "business_id", relationship = "one-to-one") |>
  mutate(rebuilt_eligible_reviews = coalesce(rebuilt_eligible_reviews, 0L))
reviewer_comparison_summary <- tibble(
  review_population = c("All reviewers: raw-star comparison",
                       "Reviewers of at least five distinct selected restaurants: primary normalized scores"),
  users = c(nrow(comparison_reviewer_activity), nrow(comparison_eligible_users)),
  reviews = c(nrow(reviews_with_restaurants), nrow(comparison_eligible_reviews)),
  restaurants_with_scores = c(nrow(restaurant_bayesian_comparison),
    n_distinct(comparison_eligible_reviews$business_id))
)
top10_ids <- function(rank_column) {
  reviewer_threshold_restaurant_comparison |>
    filter(!is.na(.data[[rank_column]]), .data[[rank_column]] <= 10L) |>
    pull(business_id)
}
stopifnot(
  nrow(reviewer_threshold_restaurant_comparison) == nrow(restaurant_details),
  !anyDuplicated(reviewer_threshold_restaurant_comparison$business_id),
  setequal(reviewer_threshold_restaurant_comparison$business_id, restaurant_details$business_id),
  all(reviewer_count_check$eligible_reviews == reviewer_count_check$rebuilt_eligible_reviews),
  all(comparison_eligible_users$restaurants_reviewed >= minimum_reviewer_restaurants),
  all(is.na(reviewer_threshold_restaurant_comparison$primary_score) ==
        (reviewer_threshold_restaurant_comparison$eligible_reviews == 0L))
)
reviewer_threshold_restaurant_analysis <- list(
  primary_method = "eligible_normalized",
  minimum_user_restaurants = minimum_reviewer_restaurants,
  restaurant_review_cutoff_applied = FALSE,
  user_activity_scope = "Distinct business_id values reviewed within the accepted European/Mediterranean restaurant group",
  summary = reviewer_comparison_summary,
  parameters = bayesian_restaurant_analysis$parameters,
  comparison = reviewer_threshold_restaurant_comparison,
  ranked_primary_normalized = reviewer_threshold_restaurant_comparison,
  ranked_all_reviewers = reviewer_threshold_restaurant_comparison |>
    arrange(rank_all_reviewers, desc(all_reviews), business_id),
  ranked_eligible_reviewers = reviewer_threshold_restaurant_comparison |>
    arrange(rank_eligible_reviewers, desc(eligible_reviews), business_id),
  top10_shared_all_vs_eligible_raw = length(intersect(
    top10_ids("rank_all_reviewers"), top10_ids("rank_eligible_reviewers"))),
  top10_shared_all_vs_normalized = length(intersect(
    top10_ids("rank_all_reviewers"), top10_ids("rank_normalized"))),
  top10_shared_eligible_raw_vs_normalized = length(intersect(
    top10_ids("rank_eligible_reviewers"), top10_ids("rank_normalized"))),
  restaurants_without_eligible_reviews = reviewer_threshold_restaurant_comparison |>
    filter(eligible_reviews == 0L),
  rules = paste(
    "Primary: Bayesian rating of stars minus the user's mean stars in the selected restaurant group.",
    "Require at least five distinct selected business IDs reviewed per user; retain all their selected-group review records.",
    "The user's mean includes the review being centered and weights individual review records equally.",
    "C = 0 for normalized deviations; keep the existing unrounded mean-based m across methods.",
    "No restaurant review-count cutoff; zero eligible reviews means an unranked NA primary score.",
    "ranked_all_reviewers and ranked_eligible_reviewers retain raw-star comparison rankings.",
    "Rank all unrounded scores descending; exact ties share the minimum rank.",
    "rank_change_normalization compares raw and normalized scores using the same eligible reviews."
  )
)
saveRDS(reviewer_threshold_restaurant_comparison,
        "data/new_orleans/reviewer_threshold_restaurant_comparison.rds", compress = "xz")
saveRDS(reviewer_threshold_restaurant_analysis,
        "data/new_orleans/reviewer_threshold_restaurant_analysis.rds", compress = "xz")

reviewer_rank_plot_data <- reviewer_threshold_restaurant_comparison |>
  filter(eligible_reviews > 0L)
reviewer_threshold_rank_plot <- ggplot(reviewer_rank_plot_data,
  aes(x = rank_eligible_reviewers, y = rank_normalized,
      color = rank_change_normalization)) +
  annotate("segment", x = 1, y = 1,
           xend = nrow(reviewer_rank_plot_data), yend = nrow(reviewer_rank_plot_data),
           linetype = "dashed", color = "grey60") +
  geom_point(size = 2.1, alpha = 0.8) +
  scale_color_gradient2(low = "#B2182B", mid = "grey75", high = "#2166AC",
                        midpoint = 0, name = "Rank\nimprovement") +
  scale_x_continuous(breaks = c(1, 50, 100, 150, 200, 250)) +
  scale_y_reverse(breaks = c(1, 50, 100, 150, 200, 250)) +
  labs(title = "Restaurant rank changes after reviewer normalization",
       subtitle = "Same eligible reviews in both views; users reviewed at least five distinct selected restaurants",
       x = "Rank using qualifying users' raw stars",
       y = "Primary normalized Bayesian rank (1 = best)",
       caption = paste(
         "Each point is one of 250 scored business IDs. Blue indicates improved rank; dashed line indicates no change.",
         "All 252 business IDs remain in the tables; two have no eligible reviews. No restaurant review minimum is imposed.",
         sep = "\n")) +
  theme_minimal(base_size = 12)
ggsave("figures/reviewer_threshold_restaurant_comparison.png", reviewer_threshold_rank_plot,
       width = 10, height = 7, dpi = 160, bg = "white")
print(reviewer_comparison_summary, n = Inf, width = Inf)


# Step 12: map the saved primary top 10 using official NSA and ward polygons.
source("R/map_top10.R")

if (interactive()) {
  View(analysis_restaurants)
  View(analysis_reviews)
  View(analysis_cohort_checks)
  View(strict_geography_exclusions)
  View(geographic_comparison)
  View(geographic_area_summary)
  View(geography_quality_checks)
  View(geography_check_summary)
  View(reviewer_baselines)
  View(eligible_adjusted_reviews)
  View(review_normalization_retention)
  View(eligible_reviews_with_restaurants)
  View(review_restaurant_join_checks)
  View(restaurant_bayesian_comparison)
  View(bayesian_restaurant_analysis$top10)
  View(bayesian_sensitivity_summary)
  View(geographic_area_directory)
  View(geographic_pattern_comparison$focus_counts)
  View(annual_area_activity)
  View(nsa_ward_bayesian_ratings)
  View(listing_id_audit)
  View(reviewer_threshold_restaurant_analysis$ranked_all_reviewers)
  View(reviewer_threshold_restaurant_analysis$ranked_eligible_reviewers)
  View(reviewer_threshold_restaurant_analysis$ranked_primary_normalized)
  print(geography_comparison_plot)
  print(bayesian_top10_plot)
  print(reviewer_comparison_plot)
  print(count_map)
  print(count_map_detail)
  print(review_activity_plot)
  print(area_bayesian_map)
  print(reviewer_threshold_rank_plot)
}
