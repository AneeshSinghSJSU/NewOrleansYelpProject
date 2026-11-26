# Step 12: map the primary normalized Bayesian top 10 on official City polygons.
# Run source("R/map_top10.R") from the RStudio project root.
# Uses the existing cached boundaries and scores; no downloads or new packages.
library(dplyr)
library(sf)
library(ggplot2)

map_bayesian_analysis <- readRDS("data/new_orleans/bayesian_restaurant_analysis.rds")
map_comparison <- readRDS("data/new_orleans/reviewer_threshold_restaurant_analysis.rds")
map_geography <- readRDS("data/new_orleans/geographic_analysis.rds")
map_restaurants <- readRDS("data/new_orleans/european_restaurants_strict_new_orleans.rds")
map_normalization <- readRDS("data/new_orleans/review_normalization_summary.rds")

map_top10 <- map_bayesian_analysis$top10 |>
  arrange(primary_rank, desc(eligible_reviews), business_id) |>
  select(primary_rank, business_id, business_name, address, primary_score,
         eligible_reviews, longitude, latitude)
map_expected_top10 <- map_comparison$ranked_primary_normalized |>
  filter(!is.na(primary_rank), primary_rank <= 10L)
stopifnot(
  map_bayesian_analysis$primary_method == "eligible_normalized",
  map_comparison$primary_method == "eligible_normalized",
  map_normalization$minimum_reviewer_restaurants == 5L,
  nrow(map_top10) == 10L, !anyDuplicated(map_top10$business_id),
  identical(map_top10$primary_rank, 1:10),
  identical(map_top10$business_id, map_expected_top10$business_id),
  identical(map_top10$primary_score, map_expected_top10$primary_score),
  all(is.finite(map_top10$longitude)), all(is.finite(map_top10$latitude))
)
map_original_rows <- match(map_top10$business_id, map_restaurants$business_id)
stopifnot(!anyNA(map_original_rows))
for (column in c("business_name", "address", "longitude", "latitude")) {
  stopifnot(identical(map_top10[[column]], map_restaurants[[column]][map_original_rows]))
}

top10_map_points <- st_as_sf(map_top10, coords = c("longitude", "latitude"),
                            crs = 4326, remove = FALSE) |>
  st_transform(st_crs(map_geography$boundaries$nsa))
stopifnot(st_crs(top10_map_points)$units_gdal == "metre")
top10_map_sources <- map_geography$source_audit |>
  filter(geographic_system %in% c("Neighborhood Statistical Areas", "Wards"))
stopifnot(nrow(top10_map_sources) == 2L,
          all(grepl("^https://maps[.]nola[.]gov/", top10_map_sources$source_url)))

top10_map_locations <- as_tibble(map_top10)
top10_map_polygons <- list()
map_check_rows <- list()
for (key in c("nsa", "ward")) {
  system <- if (key == "nsa") "Neighborhood Statistical Areas" else "Wards"
  polygons <- map_geography$boundaries[[key]] |> st_transform(st_crs(top10_map_points))
  stopifnot(nrow(polygons) == if (key == "nsa") 72L else 17L,
            !anyDuplicated(polygons$area_id), all(st_is_valid(polygons)))
  hits <- st_within(top10_map_points, polygons)
  stopifnot(all(lengths(hits) == 1L))
  rows <- unlist(hits, use.names = FALSE)
  top10_map_locations[[paste0(key, "_id")]] <- polygons$area_id[rows]
  top10_map_locations[[paste0(key, "_name")]] <- polygons$area_name[rows]
  original <- map_geography$assignments |>
    filter(geographic_system == system)
  original_ids <- original$area_id[match(map_top10$business_id, original$business_id)]
  stopifnot(identical(polygons$area_id[rows], original_ids))
  counts <- tabulate(rows, nbins = nrow(polygons))
  polygons$top10_restaurants <- counts
  polygons$map_group <- factor(if_else(counts > 0L, "Contains a top-10 restaurant", "Other area"),
    levels = c("Contains a top-10 restaurant", "Other area"))
  top10_map_polygons[[key]] <- polygons
  map_check_rows[[key]] <- tibble(
    geographic_system = system, number_of_areas = nrow(polygons),
    restaurants_mapped = nrow(top10_map_points),
    unique_business_ids = n_distinct(top10_map_points$business_id),
    unmatched_restaurants = sum(lengths(hits) == 0L),
    multiply_matched_restaurants = sum(lengths(hits) > 1L),
    assignments_match_saved = identical(polygons$area_id[rows], original_ids),
    total_restaurants_in_polygons = sum(counts)
  )
}
top10_map_checks <- bind_rows(map_check_rows)

# Labels use two outside columns, ordered by northing with a minimum gap.
# Points stay at their original coordinates; segments connect labels to them.
map_xy <- st_coordinates(top10_map_points)
top10_map_labels <- top10_map_locations |>
  mutate(point_x = map_xy[, 1], point_y = map_xy[, 2],
         map_label = paste0(primary_rank, ". ", business_name), label_y = NA_real_)
map_point_box <- st_bbox(top10_map_points)
map_western_ids <- top10_map_labels |>
  arrange(point_x, primary_rank) |> slice_head(n = 5L) |> pull(business_id)
top10_map_labels <- top10_map_labels |>
  mutate(side = if_else(business_id %in% map_western_ids, "left", "right"))
for (side in c("left", "right")) {
  rows <- which(top10_map_labels$side == side)
  rows <- rows[order(top10_map_labels$point_y[rows])]
  packed_y <- top10_map_labels$point_y[rows]
  for (i in seq_along(packed_y)[-1]) packed_y[i] <- max(packed_y[i], packed_y[i - 1L] + 850)
  packed_y <- packed_y - max(0, max(packed_y) - (map_point_box["ymax"] + 300))
  top10_map_labels$label_y[rows] <- unname(packed_y)
}
top10_map_labels <- top10_map_labels |>
  mutate(label_x = if_else(side == "left", unname(map_point_box["xmin"]) - 450,
                          unname(map_point_box["xmax"]) + 450),
         label_hjust = if_else(side == "left", 1, 0))
top10_map_extent <- c(xmin = unname(map_point_box["xmin"]) - 2900,
                     xmax = unname(map_point_box["xmax"]) + 2900,
                     ymin = unname(map_point_box["ymin"]) - 1500,
                     ymax = unname(map_point_box["ymax"]) + 1000)
stopifnot(!anyNA(top10_map_labels$label_y),
          all(top10_map_labels$point_x > top10_map_extent["xmin"] &
                top10_map_labels$point_x < top10_map_extent["xmax"]),
          all(top10_map_labels$point_y > top10_map_extent["ymin"] &
                top10_map_labels$point_y < top10_map_extent["ymax"]))

make_top10_map <- function(key) {
  # Building an inset needs font metrics. A null device prevents Rscript
  # from creating its default Rplots.pdf when no graphics device is open.
  if (grDevices::dev.cur() == 1L) {
    grDevices::pdf(file = NULL)
    on.exit(grDevices::dev.off(), add = TRUE)
  }
  polygons <- top10_map_polygons[[key]]
  system <- if (key == "nsa") "Neighborhood Statistical Areas" else "wards"
  overview <- ggplot() +
    geom_sf(data = polygons, fill = "grey96", color = "grey60", linewidth = 0.12) +
    annotate("rect", xmin = top10_map_extent["xmin"], xmax = top10_map_extent["xmax"],
             ymin = top10_map_extent["ymin"], ymax = top10_map_extent["ymax"],
             fill = NA, color = "#B2182B", linewidth = 0.5) +
    geom_sf(data = top10_map_points, color = "#B2182B", size = 0.6) +
    coord_sf(datum = NA, expand = FALSE) +
    labs(title = "City context; red box = main view") +
    theme_void(base_size = 8) +
    theme(plot.background = element_rect(fill = "white", color = "grey65", linewidth = 0.3),
          plot.title = element_text(size = 8, hjust = 0.5), plot.margin = margin(5, 5, 5, 5))
  bar_x <- unname(map_point_box["xmin"]) + 500
  bar_y <- unname(map_point_box["ymin"]) - 850
  arrow_x <- unname(map_point_box["xmax"]) + 1700
  ggplot() +
    geom_sf(data = polygons, aes(fill = map_group), color = "grey55", linewidth = 0.35) +
    scale_fill_manual(values = c("Contains a top-10 restaurant" = "#D3E8F0", "Other area" = "#F3F3F3"),
                      name = NULL, drop = FALSE) +
    annotation_custom(ggplotGrob(overview),
      xmin = unname(map_point_box["xmin"]) + 150,
      xmax = unname(map_point_box["xmin"]) + 2650,
      ymin = unname(map_point_box["ymax"]) - 2700,
      ymax = unname(map_point_box["ymax"]) - 250) +
    geom_segment(data = top10_map_labels,
      aes(x = point_x, y = point_y, xend = label_x, yend = label_y),
      color = "grey40", linewidth = 0.4) +
    geom_point(data = top10_map_labels, aes(x = point_x, y = point_y),
               shape = 21, size = 7.2, stroke = 0.4, fill = "#B2182B", color = "white") +
    geom_text(data = top10_map_labels, aes(x = point_x, y = point_y, label = primary_rank),
              size = 3.4, color = "white", fontface = "bold") +
    geom_label(data = top10_map_labels,
      aes(x = label_x, y = label_y, label = map_label, hjust = label_hjust),
      size = 3.7, linewidth = 0.25, fill = "white", color = "#172B3A",
      label.padding = grid::unit(0.25, "lines")) +
    annotate("segment", x = bar_x, xend = bar_x + 2000, y = bar_y, yend = bar_y,
             linewidth = 0.8, color = "grey25") +
    annotate("segment", x = c(bar_x, bar_x + 2000), xend = c(bar_x, bar_x + 2000),
             y = bar_y - 80, yend = bar_y + 80, linewidth = 0.6, color = "grey25") +
    annotate("text", x = bar_x + 1000, y = bar_y - 250, label = "2 km", size = 3.3) +
    annotate("segment", x = arrow_x, xend = arrow_x,
             y = map_point_box["ymax"] - 700, yend = map_point_box["ymax"] - 50,
             arrow = grid::arrow(length = grid::unit(0.14, "inches")), linewidth = 0.6) +
    annotate("text", x = arrow_x, y = map_point_box["ymax"] + 170, label = "N", size = 4) +
    coord_sf(crs = st_crs(top10_map_points), datum = NA, expand = FALSE,
             xlim = top10_map_extent[c("xmin", "xmax")],
             ylim = top10_map_extent[c("ymin", "ymax")]) +
    labs(title = paste("Top 10 European/Mediterranean restaurants:", system),
         subtitle = "Ranked by normalized Bayesian ratings; users reviewed at least five distinct selected restaurants",
         caption = paste(
           "Boundaries: City of New Orleans GIS, clipped to the accepted New Orleans study boundary. Inset shows the full city.",
           "Historical Yelp snapshot. C = 0; m = 266.376984. Numbered points retain their saved coordinates; lines connect labels.",
           sep = "\n")) +
    theme_void(base_size = 12) +
    theme(plot.title = element_text(face = "bold", size = 16),
          plot.subtitle = element_text(size = 11, margin = margin(b = 10)),
          legend.position = "bottom", legend.text = element_text(size = 10),
          plot.caption = element_text(hjust = 0, size = 9, lineheight = 1.15),
          plot.margin = margin(15, 15, 12, 15), plot.background = element_rect(fill = "white", color = NA))
}

top10_nsa_map <- make_top10_map("nsa")
top10_ward_map <- make_top10_map("ward")
for (key in c("nsa", "ward")) {
  plot <- if (key == "nsa") top10_nsa_map else top10_ward_map
  stem <- paste0("figures/top10_restaurants_", key, "_map")
  ggsave(paste0(stem, ".png"), plot, width = 13, height = 10, dpi = 200, bg = "white")
  ggsave(paste0(stem, ".pdf"), plot, width = 13, height = 10, useDingbats = FALSE, bg = "white")
}
saveRDS(top10_map_locations, "data/new_orleans/top10_restaurant_locations.rds", compress = "xz")
top10_map_analysis <- list(
  primary_method = "eligible_normalized", points = top10_map_points,
  locations = top10_map_locations, polygons = top10_map_polygons,
  labels = top10_map_labels, sources = top10_map_sources,
  parameters = map_bayesian_analysis$parameters,
  checks = top10_map_checks, extent = top10_map_extent,
  coordinate_rule = "Original longitude/latitude transformed from EPSG:4326 to EPSG:26982; points are never nudged.",
  display_rule = "Main view zooms to the top 10; full-city inset retains all official study-area polygons. Label positions are display-only."
)
saveRDS(top10_map_analysis, "data/new_orleans/top10_restaurant_maps.rds", compress = "xz")
print(top10_map_checks, n = Inf, width = Inf)
if (interactive()) {
  View(top10_map_locations)
  print(top10_nsa_map)
  print(top10_ward_map)
}
