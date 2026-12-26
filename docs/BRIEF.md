# Brief: Umweg

An Android app for the more scenic way, on foot and by bicycle or e-scooter. No car, no motorbike. Not a prototype.
Cleaned-up version of the original brief, without private details.

## Decided by the client
- **Scenicness** is rated automatically by an AI. Only on first start are there a few preferences. No sliders in everyday use.
- **Computation** on the phone without internet. The own server only supplements long distances.
- **Starting regions:** Dénia (Costa Blanca) and Hamburg. Both must work really well.
- **Code:** private GitHub repo. Licence MITNC-1.0; data under ODbL keeps its licence.

## Core
1. Search for a destination or pick it on the map, get the most scenic route, be guided step by step (map, voice, vibration, rerouting, screen off).
2. AI rates every way, takes preferences into account and quietly keeps learning.
3. Everything offline once a region is loaded: map, search, routing, guidance.
4. Material 3 Expressive throughout.

## Special features, in this order
1. **Detour in moderation:** three cards “Most scenic”, “Balanced”, “Direct” with extra time; optionally “I have to be there by …”.
2. **“Why scenic?”:** explanation only from real data; line coloured by scenicness.
3. **Just get out:** round trip of 30 / 60 / 90 minutes.
4. **Time of day counts:** sun position offline; shade in summer, sunset at the viewpoint, at night lit and busy.
5. **Phone in the pocket:** voice and distinguishable vibration patterns, notice before scenic points.
6. **Learning without a questionnaire:** one-tap feedback, deviations, aborted trips; local and resettable.
7. **Look back:** map, highlights, distance; stored locally.
8. **Share:** link or GPX, start and destination can be trimmed, no account.
9. **Android extras:** live notification, “Just get out” widget, `geo:` links.

First the core in high quality, then the list from top to bottom. Better to leave something out than half finished; what is missing is stated honestly in the report.

## Safety comes before scenicness
- Only permitted and passable ways: access rules, private ways, stairs for bikes, military and port areas, `sac_scale`, motorways.
- E-scooter as its own profile following the rules in Spain and Germany, with source and date.
- Heavily downgrade dangerous roads without pavement or cycle path. No remote cliff or mountain paths at night.

## Server and privacy
- Server only on `127.0.0.1` and on the private network. Public only after consent, then with request limiting.
- The server stores no locations and no routes. The app only sends when nothing works locally, and shows that it does.
- No trackers. No private addresses in the repo; test points are public places.

## Design
Springy motion, morphing shapes, emphasised typography, button groups, floating toolbar, wavy progress indicator, dynamic colours. Map style follows the colour scheme, light and dark. The appearance of the scenic route is a special moment. Guidance readable at a glance, in the sun, with one hand. Own icon with themed icon. Accessible (TalkBack, 200 % font, reduced motion, never colour alone). German, English, Spanish.

## Done means
- **Routing:** property tests (only permitted ways, budget met, on small graphs as good as exhaustive search). 200 random pairs per region each: direct route compared with an established router, large deviations explained.
- **Scenicness:** measured on spatially separate test data and compared with a simple rule. If the rule is better, the rule applies. At least 20 routes per region viewed and judged.
- **Guidance:** noisy GPS traces with deviation, GPS loss, phone call, screen off, killed process.
- **Speed:** target under 2 s for 10 km on the phone; the measured value is stated. Battery use measured.
- **Interface:** every screen light, dark, large font, landscape; including empty, loading and error states.
- **Delivery:** signed release APK on the phone, checked offline. Keys only outside the repo.
- **Verification:** independent reviews for correctness, security/privacy and design; confirmed bugs fixed.
- No number without a measurement.

## Extension of 25.12.2026 (takes precedence over the above)
- **Name Longcut**, package `io.github.norobb.longcut`. Main language English, plus de, es, ca, fr, it, pt, nl, pl, tr. International, not just two regions.
- **Own design language** “Fingerpost” (`DESIGN-LANGUAGE.md`), built on Material 3 Expressive. Nothing may look generic or machine-made.
- **Car as a fourth mode of travel:** scenic drives with speed limits, one-way streets, turn restrictions. Bicycle without motor.
- **No server.** Everything computes on the device. Region packages are downloads on GitHub.
- **First start:** questions that really capture taste (picture pairs instead of sliders), then a hands-on tutorial.
- **AI services optional, with your own key:** Gemini, OpenAI, Anthropic and any OpenAI-compatible service. A wish in your own words becomes a request; route description only from route data. Without a key nothing of the core is missing.
- **Website** on GitHub Pages with the real computing core in the browser, a clickable **README**, logo and brand.
- **Wrap-up:** an independent agent uses the app and website like a normal person. Test in the emulator on the laptop.

## Extension of 25.12.2026, evening (takes precedence over the above)
- **Map from the network:** the map can be streamed while viewing instead of occupying storage on the phone. Downloading for offline use remains possible. Provider still open, research in progress.
- **Pleasant voices:** voice guidance with a natural voice, male and female selectable.
- **Smarter announcements:** do not always say the whole street name. Name only where it helps (car in town, on foot at certain spots). On the motorway only the exit number.
- **View at the turn:** when approaching by car, the map switches to a top-down view and zooms in. Plus 3D buildings.
- **The best of the others:** take good ideas from Waze, Google Maps and Apple Maps and combine them, as far as they work without an own server and without tracking.
- **Everything free:** neither app nor users may have to pay for anything. Own API keys are fine if the introduction shows step by step how anyone can get a free one; skipping is always possible.

## Extension of 25.12.2026, 18:30 (takes precedence over the above)
- **Really the most scenic way:** “Most scenic” may be noticeably longer and must visibly run differently. Touchstone Castell de Dénia: along the sea, not along the road.
- **Shops:** search shops, eateries and services from OpenStreetMap, tap them on the map, see opening hours, be guided there. Offline.
- **Traffic, roadworks, closures:** from free, official sources directly from the phone, only when switched on. The route avoids closures and factors in congestion. Where there is no source, the app says so; your own free key (e.g. TomTom) fills gaps.
- **Speed cameras:** fixed cameras in the region package, warning with distance, permitted and current speed like in well-known camera apps. Observe the legal situation per country: off by default where it is forbidden for drivers, with a clear explanation.
- **Android Auto.**
- **Icon** balanced in a round mask too; rework the mark once more.
- **Website** nicer and hands-on, in the spirit of the main website. The map is there immediately, without a load button, showing New York.
- Builds and data stay in `build/` of the project folder: ignored by git and by the folder sync.

Related specifications:
- Speed cameras are a separate section in `graph.bin`. Shops are in `search.bin`.
- Traffic reports go into the route request as a list: `live: [{line: [[lat, lon], …], closed: bool, delay_s: f64}]`. The core assigns them to the edges; the app only fetches them.
- OSM values and raster values stay in one file. Every source is listed with its licence in the package. Elevations from OSM are not mixed with the elevation model.
