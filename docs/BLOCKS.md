# Blocks

Everything on a slide is a block: text, shapes, lines, images, timers, results and live screens. Each type is
encapsulated behind one interface. Editor, inspector, projector, checks, clipboard, Figma import and the tools for AI
apps only use this interface; none of them asks for a certain type.

## What a block is in the file

```json
{ "id": "title", "type": "text", "x": 5, "y": 9, "w": 60, "h": 12, "opacity": 1,
  "properties": { "text": "**Hallo**", "style": { "font": "Geist", "size": 110 } } }
```

- **Shared fields** are the same for every type: `id`, `type`, `x`, `y`, `w`, `h`, `rotation`, `opacity`.
- **`properties`** belongs to the type. Nobody but the type's definition knows what is in it.
- Animations refer to a block only through `id` and the shared fields, so they work for every type. A type whose content
  has parts, such as the lines of a text, can let them appear one by one (`partCount`).
- Unknown types, properties and values survive saving. An unknown type draws nothing.
- The older flat form, with the properties next to the shared fields, is still read (see
  [FILE-FORMAT.md](FILE-FORMAT.md)).

## Where the code is

| | Mac app | Web version |
| --- | --- | --- |
| Interface | `cuedeck/Blocks/Interface/BlockDefinition.swift` | `web/src/blocks/definition.ts` |
| List of types | `cuedeck/Blocks/Interface/BlockRegistry.swift` | `web/src/blocks/registry.ts` |
| One folder per type | `cuedeck/Blocks/Text/`, `Shape/`, `Line/`, `Image/`, `Timer/`, `TimerResult/`, `Screen/` | `web/src/blocks/text/`, `shape/`, … |
| Used by several types | `cuedeck/Blocks/Shared/` | `web/src/blocks/shared/` |

Ids, property names and kinds are the same in both. The web version only draws and edits what it can show, so its
interface is smaller.

## The interface (Mac)

Only the first group is required; everything else has a default.

| Part | Members of `BlockDefinition` |
| --- | --- |
| Identity | `type`, `presets` (entries in bar, menu and search: title, icon, size, group, key, search words and starting values), `help` |
| Properties | `properties`: a description of each property as data, see below |
| Drawing | `view(for:)`, used by editor, thumbnails, projector, presenter view and `DeckRenderer` |
| Animation | `partCount(of:)` and `view(for:part:)` for parts that appear one by one; on the web `partCount` and the `part` of the view |
| Magic move | `blend(_:_:_:)`: the properties on their way from one slide to the next; by default from the descriptions: numbers, colors and areas change gradually, any other difference lets one block fade into the other. On the web `blend`. |
| Inspector | `inspector(_:)`; by default built from `properties` |
| Drawing a new one | `place(_:from:to:)`, by default the frame between two corners; lines run from point to point |
| On the slide | `editMode(for:_:)` (writing text, cropping), `handles(of:)` (line ends), `outline(of:)` (where a click counts), `keepsProportions`, `hasDashedOutline`, `minimumSize`, `editsNewBlocks` |
| Derived values | `update(_:since:)` after every change, e.g. line breaks and height of a text |
| Files and clipboard | `fileTypes`, `content(ofFile:)`, `contents(of:)`, `replaceContent(of:with:)`, `plainText(of:)` |
| While presenting | `prepare(_:media:)` before the slide is shown, `controlledTimers(of:)` for the keys |
| Checks and AI apps | `check(_:_:)`, `naturalHeight(of:media:)` |
| Figma | `figmaKinds`, `connect(_:toFigmaLabel:in:)` |

A view gets what is live (timers, results, sources, pictures) from `BlockContext` in the environment.

### Properties as data

`PropertyDescription` has a name, a title for the inspector, a kind, the value that counts when it is missing
(`standard`) and a short text for AI apps. Kinds: `text`, `markup`, `number` (range, unit), `toggle`, `color`, `font`,
`choice`, `dashes`, `timer`, `source`, `media`, `area`, `group`, `automatic`.

These descriptions alone give a type:

- its inspector section (`PropertySections`),
- checks for unusable values, missing timers, devices and pictures, and unknown names (`BlockCheck`),
- its part of the MCP tools and the guide (`AssistantBlocks`),
- its timers, devices and pictures being taken along when it is copied to another presentation.

In code, a type reads its properties through a `PropertyGroup`, a typed view of the same dictionary:
`block[ShapeProperties.self].color`. Setting a value leaves unknown ones alone.

## Adding a type

1. Mac: a folder in `cuedeck/Blocks/` with the definition, its `PropertyGroup` and its view; one entry in
   `BlockRegistry.definitions`.
2. Web: a folder in `web/src/blocks/` with the definition; one entry in `blockDefinitions`. Without presets it can only
   be created in the Mac app.
3. Add the properties to the table in [FILE-FORMAT.md](FILE-FORMAT.md).

Nothing else has to change.

## What a plugin would still need

There is no plugin system. The interface is meant to allow one later; these parts are missing:

- **Loading:** a place for plugins and a registry that can change while the app runs. Today it is a fixed list.
- **A view that is not Swift:** the sandboxed app cannot load foreign Swift code. A likely way is a small web page per
  block that gets the properties and the live values; it would run in both apps.
- **Descriptions from a file:** `PropertyDescription` is plain data, but is not read from JSON yet.
- **Limits:** what a plugin may access (network, files, timers), and who approves it.
- **Traveling along:** whether a presentation contains its plugins, and a placeholder picture where one is missing.
- **Names:** types of plugins need a prefix so they cannot collide with built-in ones.
