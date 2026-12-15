# Home tiles (Books)

The Books home page (`/`) is a grid of picture tiles. It is display only: every tile opens an existing page, and nothing here changes a ledger.

## Pages

- **Home** (`/`): sections Sales, Purchases, Contacts, Products, Cash and bank, Accounting, Expenses, then **Reports** (one tile per report topic).
- **Report topic page** (`/home/reports/<topic>`): topics are accounting, sales, purchases, inventory, tax, collections. Each page has a "Back to home" link.
- A report page's "Back to list" button returns to its topic page.
- Tiles are hidden when the user lacks the permission or the feature is off. A topic with no visible report is hidden too.
- Desktop shows exactly 4 tiles per row. Smaller screens show 3, 2 or 1. On touch screens the description is always shown.

## Where the code is (fork, `packages/webapp/src`)

| What | File |
|---|---|
| Tile and topic lists | `constants/homepageOptions.tsx` (`homepageSections`, `reportTopics`) |
| Home and topic page | `containers/Homepage/HomepageContent.tsx`, `HomepageReportTopic.tsx`, `ShortcutBoxesSection.tsx` |
| Pictures | `static/json/icons.tsx` (keys start with `tile-`) |
| Look | `style/pages/HomePage/HomePage.scss` |
| Side menu | `constants/sidebarMenu.tsx`, `containers/Dashboard/Sidebar/`, `SidebarOverlay/` |
| Back button to topic | `constants/reportRoutes.ts` + `components/Dashboard/DashboardBackLink.tsx` |

## Add a tile

1. Add an entry to `homepageSections` in `homepageOptions.tsx`: `title`, `description`, `link`, `icon` and, if needed, `subject` + `ability` (permission) or `feature`.
2. Use an `icon` key that exists in `static/json/icons.tsx`. A tile with an unknown icon still works but shows no picture.
3. Add the same page to the side menu in `sidebarMenu.tsx` if it should be there too.

## Add a report to a topic (or a new topic)

1. Add the report under the right topic in `reportTopics` (`homepageOptions.tsx`).
2. Add the same link to the Reports menu in `sidebarMenu.tsx`.
3. Add the same path to the same topic in `constants/reportRoutes.ts`. **This is the sync rule.**
4. Check it: from the fork root run `node packages/webapp/scripts/check-report-routes.cjs`. It must print `OK`.

## Undo the home tiles

The fork has a tag, `astrans-reset-before-home-tiles`, on the commit just before the first tile commit (`9cfdd543c`). The tag is already on GitHub.

Safe way (keeps history, no force push). From the fork on `astrans-main`:
1. `git log --oneline astrans-reset-before-home-tiles..astrans-main` and check every listed commit is a home-tile commit (later fix commits will also be listed; decide with the owner).
2. `git revert --no-edit astrans-reset-before-home-tiles..astrans-main`
3. `git push origin astrans-main`
4. Redeploy the web app only: `python deploy\bigcapital\deploy-fork.py --only webapp`.

Quick VM-only rollback without touching GitHub: SSH to the VM, `cd /home/astrans/bigcapital-src && git fetch --tags origin && git reset --hard astrans-reset-before-home-tiles`, then `python deploy\bigcapital\deploy-fork.py --skip-pull --only webapp`. The next normal deploy pulls `astrans-main` again.

No database change is involved.

## Claude image set

A second set of isometric pictures sits next to the current ones. They use the same navy (and the same gray-blue in dark mode) as the current tiles. Details are other shades of that color, and every shade is lighter when the mouse is over the tile. Nothing on the live site uses this set until the switch is changed.

- Pictures: `packages/webapp/scripts/claude-tiles/` (rebuild with `node packages/webapp/scripts/claude-tiles/build.cjs`).
- Generated files: `src/static/json/tileIconsClaude.ts` and `src/style/pages/HomePage/_tile-set-claude.scss`.
- Switch: `src/constants/tileIconSet.ts`. It says `'claude'`, so the home page uses these pictures. Change that one word to `'current'`, rebuild the web app, and deploy to go back to the older pictures.
