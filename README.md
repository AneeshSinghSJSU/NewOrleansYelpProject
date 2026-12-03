# Yelp New Orleans Restaurant Analysis

**Author:** Aneesh Singh

## Project purpose

This project investigates where someone can find the best European and Mediterranean food in New Orleans, and how restaurant patterns compare across Neighborhood Statistical Areas and wards. It uses the Yelp Open Dataset to connect individual reviews with restaurant information, compare geographic boundaries, and account for differences in how users rate restaurants.

My main question is:

> Where can someone find the best European and Mediterranean food in New Orleans, and how do restaurant patterns compare across Neighborhood Statistical Areas and wards?

## Analysis files

| File | What it contains |
|------------------------------------|------------------------------------|
| [Quarto analysis](yelp_new_orleans_project.qmd) | The complete workflow, methods, tables, and explanations |
| [Rendered HTML report](yelp_new_orleans_project.html) | The viewable report; download and open it in a browser |
| [R/import.R](R/import.R) | Business import, chunked review import, and geographic inputs |
| [R/clean.R](R/clean.R) | Cleaning and the initial New Orleans restaurant filters |
| [R/analysis.R](R/analysis.R) | Cuisine selection, joins, geography, normalization, and Bayesian comparisons |
| [R/map_top10.R](R/map_top10.R) | The labeled top-10 maps using official NSA and ward polygons |

The filtered tables and verification results are in `data/new_orleans/`. Saved graphs and maps are in `figures/`, while the raw downloads remain in the Git-ignored `data/raw/` folder.

## Data and restaurant selection

The business file contains 150,346 records, and the complete review import scans 6,990,280 records. The first filter uses the New Orleans, LA city and state labels and requires the exact `Restaurants` category. The cuisine selection then requires a recorded price range and at least one of the selected cuisine labels.

| Population | Restaurant listings | Reviews |
|--------------------|-------------------------:|-------------------------:|
| New Orleans city-label restaurants, all cuisines | 2,261 | 476,565 |
| European/Mediterranean candidates before the boundary filter | 255 | 67,232 |
| Accepted listings inside the New Orleans boundary | 252 | 67,127 |
| Listings with reviews from qualifying users | 250 | 9,487 |

I chose a European and Mediterranean theme so that the categories would answer one related dining question. Mediterranean is included even when a listing has no other European cuisine label. The group describes the labels attached to these Yelp listings; it does not identify the nationality of their owners or customers.

| Cuisine label   | Listings in the accepted cohort |
|-----------------|--------------------------------:|
| Italian         |                             111 |
| French          |                              73 |
| Mediterranean   |                              45 |
| Spanish         |                              12 |
| Greek           |                              11 |
| Modern European |                               9 |
| Turkish         |                               6 |
| Irish           |                               5 |
| Basque          |                               3 |
| German          |                               3 |
| Polish          |                               1 |
| Russian         |                               1 |
| Ukrainian       |                               1 |

The category counts overlap. Together they give 281 memberships across 252 distinct business IDs. For example, eight listings are both Greek and Mediterranean, four are French and Modern European, and four are Mediterranean and Turkish. This is why adding the category totals would overstate the number of listings.

Labels such as Pizza or Tapas Bars do not qualify a listing on their own. It must also have one of the selected cuisine labels, the `Restaurants` label, and a recorded `RestaurantsPriceRange2` value. The price rule checks that the attribute is available; it is not a low-price cutoff. Both open and closed listings in the snapshot are retained.

### Cleaning and verification

City, state, and category labels are cleaned for capitalization and excess whitespace before matching. Blank postal codes are treated as missing, and IDs are checked for duplication. The initial cuisine candidates are spatially joined to the 2024 Census New Orleans place boundary. Three city-label candidates fall in Elmwood, Kenner, and River Ridge, leaving 252 inside the accepted study boundary. The excluded records remain available for inspection.

Reviews are filtered before restaurant details are joined using `business_id`. The joins preserve all 67,127 original reviews, all 67,127 normalized reviews, and all 9,487 qualifying-user reviews. The saved checks show no lost or duplicated reviews, no unmatched business IDs, and no changes to original review values.

The counting unit is one unique Yelp business ID. The flagged Broussard's, Meauxbar, and Tommy G's pairs have different IDs and no shared review IDs, so their records remain separate. Different IDs establish separate Yelp records, but related profiles may still represent the same establishment across ownership changes or relaunches.

## Analysis approach

The primary analysis uses reviews from users who reviewed at least **five distinct selected business IDs**. This requires experience with several listings in the group, rather than several review records for only one listing. It retains 956 of the 47,370 reviewers and 9,487 of the 67,127 reviews, or 14.13% of the reviews.

For each user, I calculate their mean stars across their review records within the selected restaurant group. Each review is then centered on that mean:

``` text
Normalized review = review stars - user's mean stars
```

A four-star review from a user whose mean is three becomes +1. A four-star review from a user whose mean is five becomes -1. This gives the ratings context: the same number of stars can represent a different response depending on how that user normally scores restaurants. The user's mean includes the review being centered, and it is based on this selected group rather than their entire Yelp history.

I use the mean baseline because it accounts for the size of every rating difference and makes each user's complete set of centered reviews average to zero. This also gives zero a consistent interpretation as that user's selected-group baseline.

### My definition of best

My definition of the best restaurant is the highest Bayesian reviewer-normalized score. The calculation uses:

``` text
B_i = (n_i * s_i + m * C) / (n_i + m)
```

- `n_i` is the number of qualifying reviews for the listing.
- `s_i` is its mean normalized review score.
- `C` is the prior mean on the same score scale.
- `m` is the prior strength, expressed as an equivalent number of reviews.

For the primary method, **C = 0** because each user's complete set of centered scores averages to zero. I use **m = 266.376984...**, the arithmetic mean all-reviewer review count across the accepted listings: 67,127 / 252. Calculations use the unrounded value.

Each raw-star comparison uses the pooled mean stars of its own review population as C. The same mean-based m is held constant across methods.

This connects the prior strength to the dataset's review volume and gives a consistent rule across the three scoring methods. It also has limitations. The mean is affected by highly reviewed listings, and it is calculated from the all-reviewer population even though the primary scores use fewer qualifying reviews. Many primary scores therefore receive substantial shrinkage toward zero. I checked half and twice this strength to see how much the choice affected the top 10.

At `n_i = m`, the observed mean and the prior receive equal weight. A listing with fewer qualifying reviews is pulled more strongly toward zero. Positive scores indicate above-baseline ratings after shrinkage, and negative scores indicate below-baseline ratings. These values are reviewer-centered deviations, not ratings out of five.

There is no additional review-count cutoff for individual restaurants. Creole Carre' and Sweet Things and Grill have no qualifying reviews, so they remain in the full comparison table with missing primary scores and ranks. The other 250 listings receive primary scores.

## Geographic comparison

I compared all five geographic systems mentioned in the instructions. The same 252 listings are assigned once within each system.

| Geographic system | Occupied areas | Listings assigned | Unmatched | Smallest occupied count | Largest occupied count |
|------------|-----------:|-----------:|-----------:|-----------:|-----------:|
| ZCTAs | 15 | 252 | 0 | 1 | 86 |
| Census tracts | 61 | 252 | 0 | 1 | 46 |
| Census block groups | 84 | 252 | 0 | 1 | 15 |
| Neighborhood Statistical Areas | 39 | 252 | 0 | 1 | 50 |
| Wards | 17 | 252 | 0 | 5 | 46 |

![Selected listings per occupied area across all five geographic systems](figures/geographic_area_counts.png)

The selected group meets the requirement of at least ten restaurants across at least seven geographic areas. The detailed directory retains all 731 available area IDs, including zero-count areas. Those are 18 ZCTAs, 184 tracts, 440 block groups, 72 NSAs, and 17 wards. Empty areas have zero selected listings and missing rating averages.

The outer boundary is the 2024 Census New Orleans place polygon. The internal layers are City-hosted, with tracts derived by merging the City's MVA 2023 block-group geometry by parent tract GEOID. The City ZCTA layer uses 2010 identifiers. Each source and derivation is recorded in the saved geographic analysis.

### Why compare NSAs and wards?

I focus on NSAs and wards because they offer two ways of looking at the same restaurant patterns. NSAs have local names and give a closer view of where selected restaurants are located. Wards provide a broader comparison, and every ward contains at least five selected listings. In comparison, 47 of the 61 occupied tracts and 70 of the 84 occupied block groups contain only one to four listings, making their averages depend heavily on a few restaurants.

NSAs have the same small-group problem in some places: 24 of the 39 occupied NSAs contain one to four listings. Comparing them with wards helps show how the boundaries affect the conclusion. I use NSAs for the local discussion and wards for the broader area comparison. Neither system is selected just because it produces the highest score.

There are also 17 recorded Yelp postal-code labels and 15 spatially assigned ZCTAs. Twelve listings have different recorded ZIP and assigned ZCTA labels. Their polygon assignments were independently verified, and both fields are preserved. ZCTAs are postal-area approximations and are kept separate from neighborhood names.

## Executive summary and comparison

Commander's Palace has the highest primary normalized Bayesian score, at 0.202073, among the 250 scored listings. Ward 12 leads the ward comparison at 0.029146 across 11 scored listings, while the Garden District leads the NSA comparison at 0.053407 across only two. These results describe the historical Yelp cohort and depend on the reviewer selection and scoring rules used here.

### Top 10 restaurants

| Rank | Restaurant | Address | Qualifying reviews | Normalized Bayesian score |
|--------------:|---------------|---------------|--------------:|--------------:|
| 1 | Commander's Palace | 1403 Washington Ave | 316 | 0.202073 |
| 2 | Shaya | 4213 Magazine St | 226 | 0.190995 |
| 3 | Restaurant August | 301 Tchoupitoulas St | 130 | 0.165665 |
| 4 | Vincent's Italian Cuisine | 7839 Saint Charles Ave | 130 | 0.129159 |
| 5 | Piccola Gelateria | 4500 Magazine St, Ste 5 | 70 | 0.114985 |
| 6 | Paladar 511 | 511 Marigny St, Ste A | 111 | 0.109726 |
| 7 | Coquette | 2800 Magazine St | 155 | 0.097526 |
| 8 | Apolline Restaurant | 4729 Magazine St | 103 | 0.094197 |
| 9 | 1000 Figs | 3141 Ponce De Leon St | 97 | 0.077419 |
| 10 | The Pelican Club | 312 Exchange Pl | 61 | 0.077066 |

Ranks use unrounded scores; only displayed values are rounded. Exact ties share the minimum rank. The maps show these same ten listings, labeled by normalized rank and name, using official City polygons. Their coordinates match the saved restaurant data, and each listing matches exactly one NSA and one ward.

![Top 10 restaurants on official Neighborhood Statistical Area boundaries](figures/top10_restaurants_nsa_map.png)

![Top 10 restaurants on official ward boundaries](figures/top10_restaurants_ward_map.png)

### What changes when the reviews are filtered and normalized?

I retain two raw-star Bayesian lists for comparison: one using all reviewers and one using the qualifying reviewers. The qualifying raw and normalized methods use the same 9,487 reviews, which makes it possible to examine the effect of centering while keeping the review records fixed.

| Restaurant | All-reviewer raw rank | Qualifying-reviewer raw rank | Primary normalized rank |
|-----------------|-----------------:|-----------------:|-----------------:|
| Commander's Palace | 9 | 1 | 1 |
| Vincent's Italian Cuisine | 16 | 7 | 4 |
| The Pelican Club | 62 | 14 | 10 |

The primary top 10 shares five listings with the all-reviewer raw top 10 and nine with the qualifying-reviewer raw top 10. In this comparison, selecting the reviewers produces a larger change in top-10 membership than centering the qualifying reviews, although centering still changes the order. The Pelican Club, for example, moves from 62 to 14 to 10. These are differences between methods applied to the same snapshot, rather than evidence of a change in quality over time.

![Rank changes from qualifying-reviewer raw scores to normalized Bayesian scores](figures/reviewer_threshold_restaurant_comparison.png)

The coverage loss matters when interpreting these changes. Only 14.13% of the reviews qualify, and restaurants have different amounts of qualifying evidence. The final list therefore answers which listings perform best under this defined reviewer-normalized method, rather than representing every review equally.

### How much does the prior strength matter?

| Prior strength m | Primary leader | Leader's score | Top-10 members shared with baseline |
|-----------------:|-----------------|-----------------:|-----------------:|
| 133.188492 | Commander's Palace | 0.261989 | 10 |
| 266.376984 | Commander's Palace | 0.202073 | 10 |
| 532.753968 | Commander's Palace | 0.138653 | 10 |

Commander's Palace remains first, and the same ten listings remain in the primary top 10 when m is halved or doubled. Their scores change as the amount of shrinkage changes. This supports the stability of the leader and membership across the tested strengths; it does not establish that every ranking position is certain or that the chosen m is uniquely correct.

### Which areas have the highest scores?

An area's score is the mean of its scored listings' primary normalized Bayesian scores. Each scored business ID contributes once. Review volume already influences the restaurant Bayesian scores, but there is no additional review weighting in the area mean. Listings without a primary score are excluded from that score denominator, with coverage counts retained.

| System | Leading area | Scored listings | Qualifying reviews | Mean normalized Bayesian score |
|---------------|---------------|--------------:|--------------:|--------------:|
| NSAs | Garden District, 11F | 2 | 373 | 0.053407 |
| Wards | Ward 12 | 11 | 601 | 0.029146 |

The distinction between counts and ratings is important here. The French Quarter NSA contains the most selected listings, with 50, followed by the Central Business District with 46. Ward 3 contains 46 and Ward 4 contains 39. On the other hand, the highest mean scores belong to the Garden District and Ward 12. A high count identifies a larger concentration of selected listings, while a high mean identifies a higher average score within that particular group.

The Garden District's mean depends on only two scored listings. Ward 12's mean describes 11, so the two leaders summarize differently sized groups. I would treat the Garden District result as a finding about those two listings, while the ward result provides a broader comparison. Neither average establishes that every restaurant in that area will perform similarly.

![Mean normalized Bayesian restaurant scores across NSAs and wards](figures/nsa_ward_mean_bayesian_ratings.png)

## Restaurant patterns over time

The annual comparison uses all selected-group reviews to count listings with at least one review in each year. This provides historical context alongside the qualifying-reviewer scoring analysis. It retains all available years, from April 11, 2005 through January 19, 2022.

The number of selected listings appearing in reviews rises from 22 in 2005 to 175 in 2017, then numbers 129 in 2021. The complete NSA/ward table includes 1,602 area-year rows, including zeros. The 2022 data end on January 19, so that year is partial.

![Annual restaurant review presence in selected NSAs and wards](figures/nsa_ward_review_activity_by_year.png)

These counts can suggest differences in restaurant activity and cultural presence, but they also reflect Yelp participation and review coverage. A listing's first review is not necessarily its opening date, and its last review is not necessarily its closure date. Every year also uses the snapshot's coordinates and cuisine labels. A ward having more selected restaurants than an NSA therefore does not, by itself, establish a demographic change. The data support a tentative discussion of restaurant patterns, while residents' ancestry or migration would require separate evidence.

## Data size and limitations

The business and review JSON files together occupy approximately 5.46 GB, including a 5.34 GB review file. The local raw folder is approximately 13.64 GB when the archive, other databases, documentation, and boundary inputs are included. I process the review file in batches of 10,000 records, retain matching restaurant IDs, and keep the fields needed for this analysis. Compressed RDS files and cached geographic inputs make later work smaller and avoid repeating the full import. The final matching dataset uses the complete review scan; a development sample was used to check the reader.

There is also a difference between the business metadata's 466,124 reviews and the 476,565 matching individual review records for the initial New Orleans restaurant group. I use the individual records for means and counts, while retaining the metadata separately.

I began with a local Yelp download. The project retains `yelp_dataset.tar` and the extracted JSON files under `data/raw/`. The main practical constraint is their size: the complete review file contains text and unrelated businesses that are unnecessary for this question. Filtering each import batch and saving compressed tables keeps the later analysis smaller. Downloading and extraction instructions are included below so the same input paths can be recreated.

The largest limitations are the historical snapshot, self-selected reviewers, missing qualifying reviews, and small geographic groups. The selection also depends on Yelp's restaurant and cuisine labels and the availability of a price attribute. Open and closed snapshot businesses remain included, so this is not a check of current availability. Different boundary vintages and possible coordinate inaccuracies affect the spatial interpretation. Finally, unique business IDs are not a fully reconciled count of physical establishments, and reviewer normalization cannot separate every scoring habit from the restaurants a person chooses to review.

## How to reproduce the analyses

1.  Use R and RStudio with Quarto support. The workflow uses dplyr, tidyr, stringr, jsonlite, sf, tigris, ggplot2, knitr, and rmarkdown. The recorded environment in `renv.lock` uses R 4.6.1 and 66 packages; a fresh-library restore has not been tested.

2.  Download the [Yelp Open Dataset](https://business.yelp.com/data/resources/open-dataset/), create a `data/raw/` folder, and extract the archive there. For the project's `yelp_dataset.tar` archive, the terminal commands are:

    ``` bash
    mkdir -p data/raw
    tar -xf data/raw/yelp_dataset.tar -C data/raw
    ```

    Place `yelp_academic_dataset_business.json` and `yelp_academic_dataset_review.json` directly in `data/raw/` if extraction creates another subfolder. The raw files and archives are excluded from GitHub by `.gitignore` because of their size.

3.  Open `yelp-new-orleans-project.Rproj` and run from the project root:

    ``` r
    source("R/analysis.R")
    ```

    This regenerates the derived tables and figures, including the top-10 maps. The workflow reuses saved filtered reviews and geographic caches. A fresh run needs the raw Yelp files and network access for missing boundary inputs.

4.  If you replace the raw Yelp dataset, rebuild the review cache explicitly:

    ``` r
    options(yelp.rebuild_reviews = TRUE)
    source("R/analysis.R")
    options(yelp.rebuild_reviews = NULL)
    ```

5.  To regenerate only the top-10 maps, run:

    ``` r
    source("R/map_top10.R")
    ```

6.  Render the detailed HTML report using RStudio's **Render** button or:

    ``` bash
    quarto render yelp_new_orleans_project.qmd
    ```

This README presents the main results directly on GitHub. The HTML report can also be downloaded and opened locally; GitHub Pages is optional and has not been configured.

### Inspecting the saved results

The main restaurant comparison is `data/new_orleans/reviewer_threshold_restaurant_analysis.rds`. The area scores are in `data/new_orleans/nsa_ward_bayesian_ratings.rds`, and the mapped locations are in `data/new_orleans/top10_restaurant_locations.rds`.

``` r
results <- readRDS("data/new_orleans/reviewer_threshold_restaurant_analysis.rds")
View(results$ranked_primary_normalized)
View(results$comparison)

area_ratings <- readRDS("data/new_orleans/nsa_ward_bayesian_ratings.rds")
View(area_ratings)
```

## Data sources

- [Yelp Open Dataset](https://business.yelp.com/data/resources/open-dataset/): business and individual review records.
- [U.S. Census 2024 cartographic boundary files](https://www.census.gov/geographies/mapping-files/2024/geo/carto-boundary-file.html): the accepted New Orleans place boundary, obtained through tigris.
- [City of New Orleans NSA polygons](https://maps.nola.gov/server/rest/services/Reference/Reference_Layers/MapServer/0) and [ward polygons](https://maps.nola.gov/server/rest/services/Administrative/Administrative_Layers/MapServer/3): the official boundaries used in the focused maps and area comparisons.
- The other City source layers, frozen metadata, assignment checks, and derivations are documented in the [complete Quarto analysis](yelp_new_orleans_project.qmd).
