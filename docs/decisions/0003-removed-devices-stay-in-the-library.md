# 0003 A removed device stays in the library

## Context
The laptop app lets the user remove a paired phone (lost, sold, replaced). The phone's token must
stop working at once. The files it sent stay on the laptop because the laptop never deletes
(spec §2). The question is whether restore (`GET /v1/library`) and `albums.json` should still list
that phone's items.

## Decision
`LibraryIndex.removeDevice(deviceId)` keeps the device record as a tombstone: `token_sha256` is
cleared and `removed_at` (UTC) is set in `devices.json`. A tombstoned device never authenticates
(`401`). `LibraryIndex.devices` lists only active devices (the laptop's devices screen, pairing);
`LibraryIndex.libraryOwners` lists all of them, and `/library` and `albums.json` use it. So a new
phone can still restore everything the removed phone backed up, under that phone's name. The
items, library and blob files of the removed device are not touched.

Pairing the same phone again creates a new device id, so restore may show two devices with the
same name; their files live in `<name>/` and collide-renamed paths as usual.

`DeviceRecord.last_seen_at` (UTC) is updated in memory on every authenticated request and written
to disk only on `PUT /inventory`, so pings and chunks never rewrite `devices.json`.

## Consequences
"Remove" means "this phone may no longer talk to the laptop", not "forget its photos". The most
common reason to remove a phone is that it is lost, and that is exactly when its backup matters.
Deleting a device's files from the laptop stays a manual action in the file system, outside the
app. An index written before this decision has no `removed_at` or `last_seen_at`; both read as null.
