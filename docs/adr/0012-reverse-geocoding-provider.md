# 0012. Geoapify for reverse geocoding

- **Status:** Accepted
- **Date:** 2026-12-03
- **Related:** ATT-05, ATT-04, ORG-04, [0004](0004-react-spa-pwa.md)

## Context

ATT-05 turns the coordinates of clock events outside a work location into a readable address. It
also suggests the address of a new work location from its map pin. The results are stored with the
clock event until the company's location retention period ends (ATT-03).

The service must meet these needs:
- allow commercial use, and allow us to store its results;
- cover Indonesia with OpenStreetMap-quality addresses;
- keep its cost low for a group of a few hundred field and remote staff;
- receive as little personal data as possible.

Events inside a work location are not geocoded. That leaves at most about 1,200 calls a day before
the cache (300 people clocking 4 times a day).

## Decision

- **Production uses [Geoapify](https://www.geoapify.com/)'s reverse geocoding API** on its free plan:
  - 3,000 calls a day;
  - up to 5 per second;
  - commercial use allowed with attribution;
  - results may be cached and stored.
  
  The owner creates the API key during OPS-01. The key is a secret in the server environment.
- **The provider sits behind a `ReverseGeocoder` adapter in `erp-api`**, with these implementations:
  - `geoapify`;
  - `nominatim`, for a self-hosted instance only;
  - `none`.
  
  Configuration: `GEOCODER_PROVIDER`, `GEOCODER_API_KEY`, `GEOCODER_URL`, `GEOCODER_RATE_PER_SECOND`.
  Development and CI use `none` unless a key is set. Tests use recorded responses, and CI never calls a
  live provider.
- **Only coordinates are sent,** rounded to 4 decimals (about 11 m). No name, ID, company or time goes
  with them.
- **A per-company cache** (`geocode_cache`, 90 days) avoids repeated calls for the same place.
- **Attribution:** views with a geocoded address show "Powered by Geoapify" and "© OpenStreetMap
  contributors".
- **No new npm dependency.** The adapter uses `fetch`.

## Consequences

- **Positive:**
  - no cost at the expected volume;
  - storing addresses is allowed;
  - the adapter lets us switch provider, or self-host, by configuration;
  - the employee's identity never leaves the system.
- **Negative / trade-offs:**
  - **A third party is involved.** It sees coordinates, which are personal data under UU PDP even
    without a name. The consent notice says that addresses are looked up through a third-party map
    service without the employee's identity.
  - **Limits:**
    - if the free plan's daily limit or rate is exceeded, addresses arrive late;
    - Geoapify's limits are soft, and the daily sweep catches up on missed addresses.
  - **Geoapify is a German service,** so coordinates leave Indonesia.
- **Follow-ups:**
  - add the key to the OPS-01 secrets;
  - watch the daily call count;
  - move to a paid plan, or self-host Nominatim, if the volume grows past the free plan.

## Alternatives considered

| Option | Why not |
|---|---|
| Public OpenStreetMap Nominatim | Its usage policy discourages regular, commercial use from apps, and it offers no service level. |
| LocationIQ | Its free plan (5,000 calls a day) allows caching results for 48 hours only. Storing them needs a paid plan. |
| Google Geocoding API | 10,000 free calls a month, then USD 5 per 1,000. Its terms restrict storing results and showing them on non-Google maps. |
| Self-hosted Nominatim | No fees and no third party, but importing and updating Indonesia needs a much larger server than the single VPS (ADR 0006). |
