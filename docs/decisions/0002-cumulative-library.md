# 0002 A cumulative library per device

## Context
`PUT /v1/inventory` sends the phone's full current list and replaces the stored inventory. Restore
(`GET /v1/library`) and `albums.json` read that inventory, so a photo the user deleted from the
phone disappeared from restore on the next scan, although its file stayed on the laptop. That
breaks the rule "backups only grow" and "never delete on the laptop because of a phone deletion".

## Decision
The index keeps two lists per device:
- the **current inventory** (`index/items/<deviceId>.json`), replaced on every `PUT /inventory`; it
  drives coverage and decides which blobs a device may upload;
- the **cumulative library** (`index/library/<deviceId>.json`), which only grows. Each inventory is
  merged into it keyed by `localId + sha256`: new keys are added, known keys take the latest
  albums, filename and `takenAt`, nothing is ever removed.

`GET /v1/library` and `albums.json` list the verified blobs of the cumulative library. Both files
are written atomically before memory changes; the library is written first, so a failure between
the two writes leaves a superset on disk, never a loss. An index written before this decision has
no library file; opening it seeds the library from the current inventory.

## Consequences
Restore offers everything ever verified from a device, including photos since deleted from it.
The library file grows with every edit that changes a file's hash (a new `localId + sha256` key);
old entries stay restorable because their blobs stay on disk. Coverage is unchanged: it still
looks only at what is on the phone now.

## Addendum: order and `last_seen_at` are part of the `/library` contract
Restore keeps one item per `localId` (an edited photo keeps its `localId` and gets a new hash;
restoring every version would show it twice). Which version wins must not depend on accident.

- **Order.** Per device, the library is kept in the order keys were *last seen*. Every key listed
  by a new inventory moves to the end with that inventory's metadata; keys it does not list keep
  their place. So the **last** `GET /v1/library` entry for a `localId` within a device is the
  version the phone listed most recently. Example: edit A→B, then revert B→A: the order is
  `B, A`, and A is restored.
- **`last_seen_at`.** Each `/library` item may carry `last_seen_at` (ISO 8601 UTC): when an
  inventory last listed that `localId + sha256`. It is stored per entry in
  `index/library/<deviceId>.json`. It is optional: absent means unknown (an older server, or an
  entry written before this addendum; entries seeded from the current inventory on open take the
  device's `last_inventory_at`). `LibraryItem.lastSeenAt` in `memories_core` is nullable, so old
  and new phones and laptops keep working together.
- **Client rule.** Pick, per `deviceId + localId`, the entry with the latest `last_seen_at`; when
  it is missing on either side, fall back to the later position in the response.
