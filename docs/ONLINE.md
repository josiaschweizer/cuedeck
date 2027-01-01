# Online presentations

Accounts, sharing and working together for the Mac app and the web version, on one Supabase project. Without an account
both apps work with files as before.

## How it works

| Topic | Rule |
| --- | --- |
| Account | E-mail and password through Supabase Auth. |
| Sharing | The owner creates one link for viewing and one for editing. Viewing needs no account in the web version; editing and the Mac app do. |
| Working together | Per slide: people edit different slides at the same time. On the same slide the last saved change wins. Timers, groups, devices and settings are one unit each. |
| Live changes | Every save sends a message without content on the Realtime topic `deck:<id>`; the apps then load the deck with their own rights. While presenting, changes wait until the end. |
| Failed saves | The web version keeps unsaved changes in the browser and merges them into the online state the next time the deck is opened. The Mac app works on a local copy anyway. |
| Files in the web version | With an account, opening a file or creating a deck uploads it as a new online deck. If that fails, it opens in the browser only. |
| Timer results | Stay on each device, because several people rehearse with the same deck. |
| Export | Both apps keep reading and writing `.cuedeck` files; an online presentation can be exported at any time. |

## Structure

| Place | Contents |
| --- | --- |
| `supabase/migrations/` | Tables `decks`, `deck_slides`, `deck_members`, `deck_links`, the bucket `slides`, access rules, `save_deck()`, `join_deck()`, `find_link()` |
| `web/src/online/` | Account, loading and saving, merging, live changes |
| `cuedeck/Online/` | The same for the Mac app, plus the sharing sheet; the list and the account are in the start window (`cuedeck/Start/`, ⇧⌘O) |

- Pictures are stored by the SHA-256 of their content, so an unchanged slide is never uploaded again. The path
  always ends in `.svg`, also for PNG; the content type tells the format.
- A slide without a picture has no `svg_hash`. Other media are named in the slide's data as `media/<hash>.<ending>` and are
  uploaded and loaded with it. Both need the migration `20270101120000_slide_media.sql`; before it, such a presentation
  cannot be saved online (the whole save fails with a message, the local state is kept). Everything else works without it.
- In the slide's data the picture is still called `file`, the name that older app versions read. They cannot load a
  presentation that has a slide without a picture.
- All top-level fields of a presentation are shared, also unknown ones; `null` stands for a removed field.
- A damaged slide never replaces the good one online; the next load repairs the local copy. A presentation with damaged
  slides cannot be uploaded as a new one.
- Merging compares three states: the last common one, mine and the online one. The rules in `OnlineContent.swift` and
  `deck-changes.ts` must stay the same.
- The Mac app works on a local copy in Application Support (`Cuedeck/Online/<id>/`), so editing and presenting need no
  internet. `sync.json` next to it holds the last common state; while the presentation is open, the newest one is in the
  working folder and comes here together with the file. Renaming the file renames the presentation.
- On the Mac, loading changes by others ends the undo history, because undo restores whole documents.

## Setup

1. Run the files in `supabase/migrations/` in the SQL editor of the Supabase dashboard, in order.
2. **Authentication › Sign In / Providers › Email**: "Confirm email" stays off as long as there is no mail service
   (Supabase itself only sends to team members). Without one, forgotten passwords cannot be reset either.
3. Web: `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` in `web/.env.local` and in Vercel.
4. Mac app: `SupabaseURL`, `SupabasePublishableKey` and `CuedeckWebURL` (address of the web version, for shared links) in
   `Cuedeck-Info.plist`.

The URL and the publishable key are public by design. The secret key and the database password never belong in the repo.
