# Cuedeck for the browser

Browser version of the Mac app, for rehearsing and presenting on computers without macOS. It opens and saves the same
`.cuedeck` files. Built with Next.js, React, TypeScript and Tailwind. Without an account,
files stay in the browser; with one, they are stored online and can be shared (see [docs/ONLINE.md](../docs/ONLINE.md)).

## Run

```sh
cd web
pnpm install
pnpm dev          # http://localhost:3000
pnpm build        # production build, then pnpm start
```

For accounts and sharing, copy `.env.example` to `.env.local` and fill in the two values.

Checks: `pnpm test`, `pnpm typecheck`, `pnpm lint`.

## Differences from the Mac app

| Topic | Browser |
| --- | --- |
| Live iPhone picture | Not available. Screen blocks show a placeholder; the keys to switch the source do nothing. |
| Designing | Text, shapes, lines and images are drawn and can be moved, duplicated and deleted; they are created and styled in the Mac app. |
| Animations | Played the same in the presenter view and the projector; they are edited in the Mac app. |
| Transitions | Played the same, with automatic advance; they are set in the Mac app and kept when saving. |
| Rehearsing | «Üben» starts with the presenter view in front; B shows the slide in full screen. |
| Second screen | «Präsentieren» opens a projector window when the browser reports a second screen; the presenter view can also open it. Chrome and Edge can move it there after asking; otherwise drag it over. The first click makes it full screen. |
| Esc | Chrome and Edge pass Esc to the app. In Safari and Firefox it leaves full screen, which ends the presentation. |
| Saving | Chrome and Edge write to the opened file; after the first manual save, later changes are saved automatically. Other browsers download a copy. |
| Projects | Every opened project is also kept in the browser (IndexedDB), listed on the start page and removable there. |

## Structure

| Folder in `src/` | Contents | Mac counterpart |
| --- | --- | --- |
| `app/` | Routes: `/` (projects) and `/decks/[id]` (editor), theme colors | `App/` |
| `lib/` | File format, ZIP, timers, keys, snapping, slide bitmaps; no React state | `Document/`, `KeyRouter`, `SlideImageCache` |
| `blocks/` | One folder per block type behind one interface, see [docs/BLOCKS.md](../docs/BLOCKS.md) | `Blocks/` |
| `state/` | Stores: open deck with undo and saving, editor selection, key bindings | `CuedeckDocument`, `ResultsStore` |
| `online/` | Account, online decks, merging and live changes (Supabase) | `Online/` |
| `storage/` | `DeckRepository` and its IndexedDB implementation | – |
| `components/stage/` | Slide with its blocks, used by editor and presentation | `Slides/` |
| `components/editor/`, `presentation/`, `home/`, `ui/` | Screens and shared controls | `Views/`, `Presentation/`, `Settings/` |

- The file format is described in `docs/FILE-FORMAT.md`. A change in the Mac app has to be repeated in `lib/project.ts` and
  `lib/deck-file.ts`. Unknown fields are kept.
- With Cache Components, Next.js keeps the previous page mounted but hidden, so effects must clean up after themselves.
