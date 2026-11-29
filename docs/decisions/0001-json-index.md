# 0001 JSON files for the laptop index

## Context
The laptop keeps an index of devices, blobs and items. The NGP Flutter standard suggests `hive_ce`
for local data, but the server is pure Dart, tests start several servers in one isolate (Hive is a
global singleton), and a backup index should stay readable if the app is gone.

## Decision
`memories_server` stores its index as small JSON files under `<library>/.ngp/index/`, each written
atomically (write `*.tmp`, then rename over the old file).

## Consequences
Whole-file rewrites cost O(items) per change; fine up to tens of thousands of items. If that becomes
slow, move `blobs.json` to SQLite behind the same `LibraryIndex` class.
