# delivery

A product of rule.codes: the delivery of messages over HTTP. A client hands in a message for a destination; delivery sends it when it is due, sends it again when the destination fails, and keeps every attempt.

## What it holds

- A **message** is what is sent, where, from when, and how often at most. Its destination is an `http` or `https` address that http-client's public client would send to: this machine, private networks, a name that never resolves and an address with user information are refused. Its method, its headers and its body are the types of `IETF RFC 9110` and `Byte`, in the store too.
- An **attempt** is one try to deliver a message: the moment, what it met, and the moment from which the next attempt may be made, if one follows.
- A **standing** is where a message stands: waiting, delivered, failed or cancelled. It is not kept. It follows from the message and its attempts.
- A **lease** is one pass's hold on a due message. It ends by itself after 60 seconds, so a pass that died blocks nothing.

Time is an input: every implementation takes `now`. The name of a new message is an input too.

## Four contracts

| Contract | Kind | What it is |
|---|---|---|
| `Delivery.Messages` | what a client may ask | publish, read, cancel, list the failed, send a failed one again. The failed list is paged: `failed(limit:skip:)` gives at most `limit` messages, newest failure first, after the first `skip`; a caller that asks for no limit gets none. The QStash answer does not list them. The answerer knows the owner. |
| `Delivery.Dispatch` | what a host may ask | one pass over the messages that are due |
| `Delivery.Queue` | what the store must do | lease due messages, keep an attempt |
| `Delivery.Sender` | what an adapter must do | send one message once. Whoever composes it decides how a message is signed. |

`Delivery Store` answers `Messages` and `Queue` over any ISO 9075 database. `Delivery Dispatch` answers `Dispatch` over a queue and a sender. `Delivery HTTP Client` answers `Sender` over the public client of http-client: it resolves the destination's name, sends to no address that is not globally reachable, follows no redirect, and adds the headers its `signing` function gives for the attempt. A header of the signing replaces the message's header of the same name. A signing that gives nothing means the message is not sent, and the attempt is unreachable. A leased message names its owner, so the signing can use that owner's key. A status is the outcome; a refused address and a failed exchange are both `unreachable`. `Delivery QStash` answers the QStash API of Upstash, as the package upstash-qstash declares it, over `Messages`: `Upstash.QStash.API(over: messages, now:)`. A host that mounts it gives `HTTP.answer(request, with: api)` each request of one owner.

## Accounts

`Delivery.Accounts` is what the party that sells the service may ask: `open` an account for an owner, with an optional allowance of attempts a day, `renew` its token, and read its `usage` in a span of time. `open` and `renew` give the credentials once: the token to publish with and the two signing secrets. `Delivery.Admission` is what a host must find before it answers or signs: the account that holds a token, and an owner's account. `Delivery Store` answers both.

- A token is a `Secret.Token` of the package secret. The store keeps its SHA-256 digest, never the token. The signing secrets are kept readable, because an account may ask for them.
- The store makes no secrets and no message ids: the host gives `Delivery.Accounts` a function that makes a secret, from a source that cannot be guessed, and `Delivery.Messages` one that names a message. Either may refuse, and then nothing is kept.
- One attempt is one unit of usage, a retry included. Usage is counted from the attempts the store keeps.
- A publish for an account that used its allowance in the current day (UTC) is refused as `exhausted`. An owner without an account has no allowance.
- An owner is an opaque name the seller chooses. It is not an email address or another personal detail.

## The accounts API

`Delivery API` is the HTTP form of `Delivery.Accounts`, declared once with http-router's `HTTP.Interface`: the server answers with it and a client on another host is built from it, `Delivery.Accounts(sending:)` or `Delivery.Accounts(over:)`.

| Call | Request | Answer |
|---|---|---|
| `open` | `POST /accounts/{owner}`, with `?allowance=` when there is one | the credentials, as JSON: `token`, and `signing` with `current` and `next` |
| `renew` | `PUT /accounts/{owner}/token` | the credentials, with the new token |
| `limit` | `PUT /accounts/{owner}/allowance?allowance=` | the allowance now kept; without the parameter the account has no limit, and 0 stops it |
| `usage` | `GET /accounts/{owner}/usage?from=&to=` | `{"attempts": …}` |

- A moment travels as whole seconds since 1970; a fraction of a second is dropped.
- A refusal is a status and `{"error": "…"}`: `notFound` is 404, `unreadable` is 400 with its text, `settled` is 409, `exhausted` is 429, `unavailable` is 503. A client reads every other refusal, and an answer it cannot read, as `unavailable`.
- `Delivery.Accounts.answer(over:secret:)` is the answer for one caller: the party that sells the service. A request that is a call is answered 401 with `{"error":"unauthorized"}` unless its bearer token is the secret, compared by their digests; a request that is no call is 404. An empty secret admits nobody. The client adds the secret itself, with http-client's `bearer(_:)`; it reads a 401 as `unavailable`.
- A test sends every call through the answer in the same process and holds it equal to the store called directly, on two stores that make the same secrets.

## The server

`delivery-server`, the nested package, is the server leaf: it names the HTTP server and the database drivers, answers the QStash API under `/v2/`, the accounts API under `/accounts/` and `/health`, and runs the worker. Its README says what it reads from the environment.

## QStash over Delivery

- A publish becomes one message. The method is POST unless `Upstash-Method` says otherwise; GET, POST, PUT, PATCH and DELETE are served, and another is answered with 400. The attempts are `Upstash-Retries` plus one, and three retries when the field is absent. `Upstash-Not-Before` is the due moment; without it, `Upstash-Delay` after now; without both, now. `Content-Type` and every `Upstash-Forward-` field are the message's headers.
- A publish that asks for a feature that is not served is answered with 400 and the field's name, and nothing is kept: a callback or a failure callback and their options, a deduplication id, content-based deduplication, a retry-delay expression, a timeout, flow control, a label, redacted fields, a schedule. Any other `Upstash-` field, such as the SDK's telemetry, is read and not used.
- More than 100 retries, a delay of more than a year, and a not-before moment after the year 9999 are answered with 400.
- A destination that is not a public http or https address is answered with 400. A URL group is such a destination.
- `get` gives a message that waits, with QStash's member names and its moments in milliseconds. A message that was delivered, failed or cancelled is 404, as QStash removes a message that is done. `cancel` gives `{"cancelled": 1}`, and 404 for a message that is done or not there.
- Who asks is read by `Upstash.QStash.API.answer`: it finds the account of the bearer token and builds `Messages` for that owner. The token, a cookie and `Proxy-Authorization` are never sent on to a destination; a client that wants a credential sent gives it as `Upstash-Forward-Authorization`, which arrives as `Authorization`.

No target of this package runs a loop: a host calls `pass` on its own clock, as the server leaf does.

## Limits

- A pass sends its messages one after another under one hold of 60 seconds each. A slow destination can let a later hold end before its attempt is made, and a second pass can then send that message too.
- A pass stops at the first attempt it cannot keep. The other messages it holds wait until their hold ends.
- The sender checks the addresses a name resolves to, and the transport then resolves the name again to connect. A name whose answer changes between the two is not caught.
- An `Upstash-Forward-` field whose rest is no name of a header field makes the publish 400, and nothing is kept.
- `Upstash.QStash.Signature.headers(for:key:moment:)` gives the headers of one attempt: `Upstash-Signature`, made for that attempt over the destination as it was published and the body as it is sent, `Upstash-Message-Id` and `Upstash-Retried`. `GET /v2/keys` gives the current and next signing key of the account that asks; the store keeps them with the account. They cannot be rotated through this answer: `POST /v2/keys/rotate` is 404.
- `Upstash.QStash.API.answer(over:messages:now:)`, with `over` the `Delivery.Admission` that finds the account, answers any request for the account that holds its bearer token, with that account's messages and signing keys. A call without a known token gets 401 with `{"error":"unauthorized"}`; the wording of QStash's own 401 was not compared. When the account cannot be looked up, the answer is 503. A request that is no call is 404, with or without a token. A publish over the allowance gets 429 without the `RateLimit-` fields QStash sends, so the SDK reports a rate limit without its numbers.
- `Upstash.QStash.Signature.signing(over:now:)` is the sender's signing: each attempt is signed with the current key of the message's owner. A message whose owner has no account is not sent.
- There are no schedules.
- A typed field that cannot be read, such as `Upstash-Delay: 10` without a unit, makes the request no publish, and the answer is 404 where QStash gives 400.
- A publish puts an address after a fixed path, so the request's path holds `//`. In the run by hand, http-server's Hummingbird responder passed such a path on as it was sent; no kept test shows it.
- The QStash answer was run once by hand against the SDK of Upstash itself (`@upstash/qstash` 2.13.0, on 12 December 2026), behind http-server's Hummingbird responder on macOS: publish, get, cancel and the refusal of a callback worked, and the SDK's `Receiver` verified the signature of an attempt and rejected another body. That run is not a kept test. The tests here send requests written as that SDK's source prints them.

`Delivery.Laws.violations(of:)` in `Delivery Test Support` holds the laws of the store, those of `Delivery.Accounts` and `Delivery.Admission` included, for any database. `Delivery.Laws.violations(migrating:)` holds that the second version of the schema keeps every message of the first. This package runs both on SQLite; the server leaf runs them on PostgreSQL.

## The store's two versions

The first version of the schema kept a body as Base64 text. The second keeps its bytes: it builds the table of messages again, twenty messages at a time, in one transaction that holds the table. A server of the first version cannot read or write messages once the second is installed.

```bash
swift test
```
