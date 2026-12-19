# Contacts Manager

An offline-first contacts app for Android, written in Flutter. It pages through contacts from [dummyjson](https://dummyjson.com/docs/users), keeps them in a local SQLite database, and lets you search, create, edit and delete them with or without a connection. Changes made offline wait in a sync queue and go out when the network comes back.

Flutter 3.47.9 (stable), Dart 3.13.7.

## Setup and Run

You need Flutter 3.47.9 and an Android device or emulator.

```
git clone https://github.com/SoumoparnoRoy/Contacts-Manager.git
cd Contacts-Manager
flutter pub get
flutter run
```

To build the debug APK:

```
flutter build apk --debug
```

The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.

### Generated Code

The drift, freezed and json_serializable outputs (`*.g.dart`, `*.freezed.dart`) are committed, so a fresh clone runs and tests with no code generation step. After changing an annotated file, regenerate them with:

```
dart run build_runner build
```

They are excluded from `flutter analyze` and from the format check.

## Architecture

Three layers, with dependencies pointing inward:

- **Presentation** (`lib/presentation/`): screens, widgets and Riverpod notifiers. Widgets only call use cases and watch providers; they never touch dio or the database.
- **Domain** (`lib/domain/`): the `Contact` entity, the validation rules (`ContactRules`), the sealed `Failure` type, the `ContactsRepository` and `NetworkStatus` interfaces, and one use case per action (`WatchContacts`, `LoadContactsPage`, `SearchRemoteContacts`, `CreateContact`, `UpdateContact`, `DeleteContact`, `RetryFailedSync` and a few watchers). It imports no Flutter, dio or drift code.
- **Data** (`lib/data/`): `ContactsRepositoryImpl` over a remote source (dio) and a local source (drift), the sync engine, and the connectivity adapter.

```mermaid
flowchart TD
    subgraph Presentation
        UI[Screens and widgets]
        N[Riverpod notifiers]
    end
    subgraph Domain
        UC[Use cases]
        RI[ContactsRepository interface]
        E["Contact, ContactRules, Failure"]
    end
    subgraph Data
        R[ContactsRepositoryImpl]
        L[("Local source: drift, SQLite")]
        Q[(Sync queue table)]
        RM["Remote source: dio"]
        S[SyncEngine]
        C[Connectivity]
    end
    API[("dummyjson.com/users")]

    UI --> N --> UC --> RI
    R -. implements .-> RI
    R --> L
    R --> RM
    L --- Q
    S --> Q
    S --> RM
    C --> S
    RM --> API
    L -- watch streams --> UC
```

The screens read only from the database. Loading a page or searching asks the repository to fetch from the server and store the result; the database stream then updates the screen. Creating, editing and deleting write the row and its queue entry in one transaction and return without touching the network. The `SyncEngine` is the only code that sends changes to the server.

Routing uses go_router: `/` (list), `/search`, `/contacts/new`, `/contacts/:id` and `/contacts/:id/edit`, all nested under the list so back always returns there.

Dependency injection is done with Riverpod providers. `lib/data/providers.dart` is the composition root: the database, dio, both data sources, the repository, the sync engine and every use case are providers there, and tests override any of them with fakes. Nothing is a global singleton.

## State Management and Database

**Riverpod.** Its providers handle both state and dependency injection, so there is no second tool like get_it, and every dependency can be overridden in a test. Stream providers fit a UI that watches the database.

**drift (SQLite).** Watch queries stream rows straight to the UI, which is what "the UI reads only local data" needs. It also gives typed SQL for the offline search (`LIKE` on name and email) and for the sync queue, and transactions so a change and its queue entry are always written together.

Networking is dio with connect, send and receive timeouts. Every dio error is mapped to a typed `Failure` (`NetworkFailure`, `TimeoutFailure`, `ServerFailure`, `NotFoundFailure`, `CancelledFailure`, `UnknownFailure`), and the screens switch on it exhaustively. Models are freezed and json_serializable.

## Sync Queue

Each local change writes the contact row and a queue entry in one transaction. The row's `syncStatus` (Synced, Pending, Failed) shows as a chip on the list, search and detail screens.

The queue holds at most one entry per contact. A new change to a contact with a waiting entry is merged into that entry in place, so it keeps its place in line and gets a fresh set of retries:

| Waiting | New change | Result |
|---|---|---|
| Create | Edit | One create with the latest values |
| Create | Delete | Row and entry removed; nothing is sent |
| Edit | Edit | One update with the latest values |
| Edit | Delete | One delete |
| Delete | Delete | No change |
| Delete | Edit | Refused (`NotFoundFailure`) |

`SyncEngine` (`lib/data/sync/sync_engine.dart`) sends entries oldest first, one pass at a time. A pass starts when connectivity_plus reports a network again, at app start, when the app resumes, after every write to the queue, and when a delayed retry falls due.

How a push ends:

- **Success:** the entry is removed and the contact becomes Synced.
- **No connection or a timeout:** the pass stops and nothing counts against the entry. A device can report Wi-Fi with no working internet, so a request that can't connect is treated as offline too; the engine tries again on a backoff while the device still reports a network.
- **Server error (5xx, 408, 429):** the entry is retried with exponential backoff: 2 s doubling up to 1 minute, at a random point in the upper half of each wait so many devices don't retry together. Retry times are stored in the queue (`attempts`, `nextAttemptAt`, `lastError`), so they survive a restart.
- **Other 4xx:** sending the same request again can't help, so the entry fails at once.
- **404:** see Assumptions.

After 5 failed attempts the contact turns Failed. The list shows a banner ("N changes couldn't sync") with Retry, and the contact's detail screen has Try Again. Retrying resets the entry's attempts.

### Conflict Case: A Change During a Push

The merge table above covers edit then delete while offline (one delete is sent) and create then delete (nothing is sent). The harder case is a change that lands while its entry is being sent:

1. A contact created offline is being pushed as a create.
2. While the request is out, the user deletes it, or edits it.
3. When the answer comes back, `completeEntry` compares the queue entry with what was sent:
   - The entry is gone (create then delete): nothing is left to do, and the row was already removed.
   - The entry changed after a create: the server now has the contact, so the entry becomes an update with the new values and goes out next.
   - Any other change stays queued as it is.

Failures work the same way: a failure is recorded only if the entry is still the one that was sent, so a push that fails after the user changed the contact doesn't schedule a stray retry. These cases are unit-tested in `test/data/sync/sync_engine_test.dart` and `sync_engine_triggers_test.dart`.

## Tests

```
flutter test
```

169 tests: unit tests for the repository, the sync engine (on a fake clock, with a mocktail remote source and an in-memory database), the backoff, the 404 rule, the validation rules and the use cases; and widget tests for the list, search, detail, form, delete and retry flows.

Coverage of the data and domain layers is about 90% of lines (data 89%, domain 97%), measured with `flutter test --coverage` and counted from `coverage/lcov.info` over `lib/data/` and `lib/domain/`, generated files excluded.

## Completed

Everything in the brief's must-have list:

- Paged list with a loading footer, pull-to-refresh, and loading, empty, error and offline states.
- Search by name or email, debounced at 350 ms, with the previous request cancelled and stale answers dropped. Offline it searches the local database.
- Detail screen, one validated form for create and edit (Save is locked while saving, so a double tap creates one contact), delete with a confirmation dialog that removes the row at once.
- Offline writes, the sync queue with per-row status, automatic flushing, backoff and the failed-sync banner.
- Layouts checked at 2x text on a small phone and a tablet, in both orientations.

## Skipped

The bonus items:

- Theme follows the system light or dark setting; there's no in-app choice to persist.
- No CI workflow.
- No sort options. The list is sorted by first name.
- No golden tests or illustrations.

The app targets Android only.

## Known Issues

- **Photos aren't cached to disk.** Offline, a contact whose photo hasn't loaded since the app started shows its initial instead.
- **Offline search folds case for ASCII letters only** (SQLite `LIKE`), so "élodie" won't find "Élodie" offline.
- **Names that don't start with A to Z** (accented letters, digits, other scripts) are grouped under "#" at the end of the list, to match the database's sort order.
- **A timed-out create may have reached the server.** The engine treats it as offline and sends it again later. A real backend would need an idempotency key on creates.
- **A synced create keeps its negative local id** (see Assumptions). With a server that stores creates, the fix would be a `remoteId` column for the server's id, with waiting queue entries pointed at it.
- **For one frame after the query changes,** search can still show the previous query's rows while the new results load.

## Assumptions

- **dummyjson stores no writes.** Creates, edits and deletes return a simulated success. The app keeps its own copy of every change and treats the server's answer only as "sent".
- **Refresh protection.** A refresh never overwrites a row that is pending, failed, deleted here or edited here, even after that change has synced. Without this, the next refresh would bring back the server's old values, or a contact you deleted, because the server never stored the change. Once the server keeps writes, the edited-here flag can go, and deleted rows can be purged after their delete syncs.
- **The 404 rule** (`lib/data/sync/not_found_policy.dart`): a 404 for a contact created on this device counts as synced, since dummyjson never stores creates and every later update or delete of it gets a 404. A 404 on any delete counts as synced, since the contact is already gone. A 404 when updating a server contact is a real failure: the contact is marked Failed with no retry.
- **Negative local ids.** A contact created here gets an id one below the lowest id in the database (deleted rows included) or -1, whichever is lower, so it is always negative and never clashes with a server id. dummyjson answers every create with id 209, so the app keeps its own id.
- **Phone or email.** The first name is required and the last name is optional. A contact needs at least one way to reach them, so it must have a phone number or an email; either one is enough on its own. Each is checked when filled in: an email needs one @, a dot in the domain and no spaces; a phone number is an optional leading +, then 7 to 15 digits, with spaces, dashes or brackets allowed.
- **Email search matches the part before the @.** Every dummyjson address ends in the same domain, so matching the whole address made a query like "son" hit every contact. A query that contains an @ searches the whole address, so typing an address still works.
