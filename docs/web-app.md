# Desktop web app

For premium owners: guests, rooms, payments, reported guests and reports in a browser. It reads and writes the same online storage as the phone app.

- Entry point: `lib/main_web.dart`. Screens: `lib/web/`. The phone app does not import any of it.
- Shared with the phone app: models, rent rules (`SupabaseService.rentDueForStay`), PDF reports, colours and translations.
- Online only. A change counts as done once the server has saved it; there is no copy on the computer.
- Opens only for a paid plan whose `plan_expires_at` is in the future (`hasWebAccess`). This chooses the screen. The database refuses changes from unpaid accounts (`has_active_plan`). They can still read their own records, which the phone app copies to the phone when a plan ends.
- Accounts are created in the phone app, not here.

## Try it with made-up data

    flutter run -d chrome -t test/web/demo_main.dart

Add `?lang=ml`, `?plan=free` or `?out=1` to the address.

## Build for hosting

    flutter build web -t lib/main_web.dart

Upload `build/web` to any static web host with HTTPS. Pages use `#` addresses, so no redirect rules are needed. If it is not at the root of the domain, add `--base-href /folder/`.

## Published on Cloudflare Pages

A Pages project connected to this repository publishes every change that reaches `main`:

| Setting | Value |
| --- | --- |
| Production branch | `main` |
| Framework preset | None |
| Build command | `bash tools/build_web_app.sh` |
| Build output directory | `build/web` |

The payments panel (`admin/`) is a second Pages project on the same repository, with no build command and `admin` as the output directory.
