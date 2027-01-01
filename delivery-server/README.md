# delivery-server

The server leaf of delivery: one process that answers the QStash API and the accounts API over one database, and delivers the messages that are due. What delivery is, its contracts and its limits are in the root's README, one folder up.

| Path | Who may ask | What answers |
| --- | --- | --- |
| `/v2/…` | A customer, with the bearer token of an account. | `Upstash.QStash.API.answer(over:messages:now:)`: publish, get, cancel and keys, as Upstash QStash answers them. |
| `/accounts/…` | The site that sells the service, with the shared secret as its bearer token. | `Delivery.Accounts.answer(over:secret:)`: open an account, renew its token, read its usage, and close it. Any other caller gets 401. |
| `/health` | Anyone. | 200 while the database can be read, 503 when it cannot. `/health/live` answers 200 without reading it. |

Every other path is 404. A request body is at most 1 MiB.

- **The worker.** The process runs `Delivery.Dispatch.Base.work` beside the server. It leases up to 4 messages at a time, the next ones at once while there are more, else after one second, and sends each at once, apart from the others: at most 64 at a time, and at most 7 to one origin (scheme, host and port), so a slow origin delays only its own messages. Ten slow origins with a backlog each can together take all 64 places; other messages then wait until a send ends. A lease holds a message for 60 seconds. A send gets 45 of them, the signing and the name lookup included, so that its attempt is recorded before another process can lease the message. A lease that the database refuses is tried again after one second and writes nothing; `/health` shows a database that cannot be read. SIGTERM ends the server and the worker together; a send that it cuts off is not recorded, and is made again once its lease ends.
- **Deleting.** Once an hour the process deletes each message that was delivered, failed or cancelled 30 days ago (`Delivery.Queue.purge`), and closing an account deletes all its messages at once. A message goes with its body, headers, destination and attempts; of each attempt the owner and the moment stay, so the usage that is charged does not change.
- **Sending.** A message goes out through http-client's public client over the network transport and the system's resolver: no redirect is followed, no address that is not globally reachable is sent to, and an exchange gets 30 seconds. Each attempt is signed with the current signing key of the message's owner.
- **Secrets.** A token and a signing key are each a `Secret` of the package secret: 32 bytes from Swift's `SystemRandomNumberGenerator`, the operating system's random source, written as 43 characters of Base64url. A message id is `msg_` and 18 such bytes.
- **The log.** No secret is printed or logged: the server writes one line per request, with the path and without its query, and a failure names a variable, never its value. The destination of a publish can hold a secret in its path, so that line shows `/v2/publish/<redacted>`.

## Targets

| Target | Holds |
| --- | --- |
| `Delivery Server` | The composition. `Delivery.Server.Command` reads the options and the environment and runs the server and the worker. `Delivery.Server.Served` migrates the database and holds the three answers and the dispatch. `Delivery.Message.ID.random()` makes a message id. |
| `delivery-server` | The executable. |
| `Delivery Server Check` | The server that the official QStash SDK is tried against: the composition over SQLite in memory, which writes each delivery to standard output instead of sending it; and the script that calls it with the SDK. |
| `delivery-server-check` | Its executable. With `--script` it prints the script. Never in the image. |

## The official SDK

The workflow `QStash SDK` asks npm every day for the newest version of `@upstash/qstash`. Where it is new, `Delivery.Server.Check.script` runs publish, get, cancel and the check of a delivery's signature against `delivery-server-check`, with no Upstash account and no development server, and the package is installed without its install scripts. A pass writes the version and the day in `Delivery.SDK`; a failure opens an issue with the call that broke. By hand, a given version is tried and nothing is written: `gh workflow run qstash-sdk.yml -f version=2.13.0`.

## Environment

The server reads its options from its arguments, then from the words of `DELIVERY_FLAGS`, then from these variables.

| Variable | Holds | Needed |
| --- | --- | --- |
| `DELIVERY_DATABASE_URI` | The database, a PostgreSQL address with its user and password. | This or the next. |
| `POSTGRESQL_ADDON_URI` | The same, as Clever Cloud sets it for a linked add-on. | |
| `DELIVERY_ACCOUNTS_SECRET` | The secret this server shares with the site that sells the service. That site sends it as the bearer token of every request under `/accounts/`. | Yes, with a PostgreSQL database. |
| `PORT` | The port to listen on. | Set by the host; 8080 without it. |
| `DELIVERY_FLAGS` | More arguments, such as `--bind`. | No. |

An address read from the environment asks for TLS (`sslmode=require`) unless it names a mode of its own. The shared secret is read from the environment only, never from an argument.

## Before the first release

Nothing of this exists yet. Each is set by hand, once.

1. A PostgreSQL database for delivery, and its address in `DELIVERY_DATABASE_URI` (or the host's own `POSTGRESQL_ADDON_URI`).
2. `DELIVERY_ACCOUNTS_SECRET`: a long random text, the same value here and on the site that sells the service.
3. `PORT`, if the host does not set it.
4. The host's name and its DNS. `Release.Server.delivery` in `delivery-server-release` names `https://delivery.invalid/health` as the health address; that placeholder becomes the real address.
5. The Clever CLI logged in, and the right to push `ghcr.io/rule-codes/delivery-server`.

## On this machine

```sh
swift run delivery-server --local /tmp/delivery.sqlite --port 8080
```

Without a database address the server keeps everything in SQLite: the file given with `--local`, else in memory. `DELIVERY_ACCOUNTS_SECRET` is then optional, and without it every request under `/accounts/` is refused.

## Tests

`swift test` runs the composition on SQLite in memory: an account opened through `/accounts/` publishes with its token through `/v2/publish/`, a pass sends the message signed to a client in the process, and the account's usage then reads one attempt. No test opens a socket or resolves a name. It also runs the store's laws (`Delivery.Laws.violations(of:)`, the accounts' laws included) on the Mac's PostgreSQL, the database `swift_postgresql_test`. Without a server at `localhost:5432` that suite is cancelled, not failed, so a green run then says nothing about PostgreSQL.

## What a request allocates

The suite `Request Growth Tests` fills PostgreSQL with 1024 rows in each table, then with 2048, makes each request at both sizes, and writes one line per request to the file `DELIVERY_GROWTH` names. It runs only in release on Linux, with `POSTGRES_HOST` set:

```sh
DELIVERY_GROWTH=$PWD/requests.jsonl swift test -c release --filter "Request Growth Tests"
```

`census report --kind requests` reads that file.

## Release

`lockf -k /tmp/swift-release.lock swift run --package-path delivery-server-release` runs `delivery-server-release`, in the package of that name in the server's folder (so a release starts without resolving the server's dependencies). It builds a static Linux binary, builds the image from `Dockerfile`, checks it on a throwaway PostgreSQL with the values in `Release.Server.Check.delivery` (both APIs answer 401 without a bearer token, the accounts API answers 200 with the check's own secret, another path 404), and deploys it. It has not been run: the list above comes first.
