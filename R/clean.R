# Step 2: clean New Orleans businesses and prepare the restaurant/review tables.
# Source this script on its own, or let analysis.R call it automatically.

source("R/import.R")

dir.create("data/new_orleans", recursive = TRUE, showWarnings = FALSE)

# Keep the city-wide table for category reference lists. Preserve the
# original city/state fields, while normalizing their values for matching.
new_orleans_businesses <- business |>
  filter(
    str_to_upper(str_trim(state)) == "LA",
    str_to_lower(str_squish(city)) == "new orleans"
  ) |>
  mutate(
    business_name = str_squish(name),
    categories = str_squish(categories),
    postal_code = na_if(str_trim(postal_code), ""),
    price_range = str_to_lower(str_squish(as.character(price_range)))
  ) |>
  distinct(business_id, .keep_all = TRUE)

# This label requirement applies to EVERY selected cuisine, including
# Mediterranean. Price information alone does not establish restaurant status.
all_new_orleans_restaurants <- new_orleans_businesses |>
  filter(
    !is.na(categories),
    str_detect(
      categories,
      regex("(^|,)\\s*Restaurants\\s*(,|$)", ignore_case = TRUE)
    )
  )

# Preserve the original Step 2 table's columns and all restaurants.
# Price filtering is applied only to the category-selection cohort below.
new_orleans_restaurants <- all_new_orleans_restaurants |>
  select(
    business_id, name, address, city, state, postal_code,
    latitude, longitude, stars, review_count, categories, is_open,
    good_for_meal, business_name
  )

valid_price <- function(x) {
  !is.na(x) & !x %in% c("", "none", "na", "n/a", "null")
}

priced_new_orleans_businesses <- new_orleans_businesses |>
  filter(valid_price(price_range))

restaurants_with_price <- all_new_orleans_restaurants |>
  filter(valid_price(price_range)) |>
  transmute(
    business_id, business_name, address, city, state, postal_code,
    latitude, longitude,
    business_stars = stars,
    business_review_count = review_count,
    is_open, price_range, categories
  )

saveRDS(
  new_orleans_restaurants,
  "data/new_orleans/business_new_orleans.rds",
  compress = "xz"
)

# Reuse the verified complete review import when it is available.
# For a different raw dataset, explicitly rebuild it as shown in README.md.
saved_review_file <- "data/new_orleans/reviews_new_orleans.rds"
rebuild_reviews <- isTRUE(getOption("yelp.rebuild_reviews", FALSE))

if (file.exists(saved_review_file) && !rebuild_reviews) {
  new_orleans_reviews <- readRDS(saved_review_file)
  message("Loaded the saved complete New Orleans review table.")
} else {
  review_import <- read_restaurant_reviews(
    restaurant_ids = new_orleans_restaurants$business_id
  )
  new_orleans_reviews <- review_import$reviews
  saveRDS(new_orleans_reviews, saved_review_file, compress = "xz")
  message("Review records scanned: ", review_import$records_scanned)
}

stopifnot(
  nrow(new_orleans_reviews) > 0L,
  !anyDuplicated(new_orleans_restaurants$business_id),
  !anyDuplicated(new_orleans_reviews$review_id),
  all(new_orleans_reviews$business_id %in% new_orleans_restaurants$business_id),
  all(new_orleans_restaurants$business_id %in% new_orleans_reviews$business_id),
  !anyNA(new_orleans_reviews$stars),
  all(new_orleans_reviews$stars %in% 1:5)
)

business_checks <- new_orleans_restaurants |>
  summarise(
    restaurants = n(),
    missing_latitude = sum(is.na(latitude)),
    missing_longitude = sum(is.na(longitude)),
    missing_postal_code = sum(is.na(postal_code))
  )

print(business_checks)
message(
  "Saved reviews available: ",
  format(nrow(new_orleans_reviews), big.mark = ",")
)
