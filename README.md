# delivery

The delivery of messages over HTTP

Class: product.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-works/delivery", branch: "main")`
- `.product(name: "Delivery", package: "delivery")`
- `.product(name: "Delivery SQL", package: "delivery")`
- `.product(name: "Delivery Schema", package: "delivery")`
- `.product(name: "Delivery Store", package: "delivery")`
- `.product(name: "Delivery Dispatch", package: "delivery")`
- `.product(name: "Delivery HTTP Client", package: "delivery")`
- `.product(name: "Delivery QStash", package: "delivery")`
- `.product(name: "Delivery API", package: "delivery")`
- `.product(name: "Delivery Test Support", package: "delivery")`

## Products

- `Delivery` (library)
- `Delivery SQL` (library)
- `Delivery Schema` (library)
- `Delivery Store` (library)
- `Delivery Dispatch` (library)
- `Delivery HTTP Client` (library)
- `Delivery QStash` (library)
- `Delivery API` (library)
- `Delivery Test Support` (library)

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Delivery

- `Delivery` (enum)
- `Delivery.Account` (struct)
- `Delivery.Account.Closure` (struct)
- `Delivery.Account.Credentials` (struct)
- `Delivery.Account.Limit` (struct)
- `Delivery.Account.Signing` (struct)
- `Delivery.Accounts` (struct)
- `Delivery.Accounts.Interface` (protocol)
- `Delivery.Admission` (struct)
- `Delivery.Admission.Interface` (protocol)
- `Delivery.Attempt` (struct)
- `Delivery.Attempt.Outcome` (enum)
- `Delivery.Destination` (struct)
- `Delivery.Destination.Origin` (struct)
- `Delivery.Destination.Refusal` (enum)
- `Delivery.Dispatch` (struct)
- `Delivery.Dispatch.Interface` (protocol)
- `Delivery.Header` (struct)
- `Delivery.Message` (struct)
- `Delivery.Message.Detail` (struct)
- `Delivery.Message.Draft` (struct)
- `Delivery.Message.ID` (struct)
- `Delivery.Message.Leased` (struct)
- `Delivery.Message.Standing` (enum)
- `Delivery.Messages` (struct)
- `Delivery.Messages.Interface` (protocol)
- `Delivery.Method` (enum)
- `Delivery.Owner` (struct)
- `Delivery.Queue` (struct)
- `Delivery.Queue.Interface` (protocol)
- `Delivery.Refusal` (enum)
- `Delivery.SDK` (enum)
- `Delivery.Sender` (struct)
- `Delivery.Sender.Interface` (protocol)
- `Delivery.Usage` (struct)

### Delivery_API

- `Delivery.Refusal.Reason` (struct)
- `Delivery.Refusal.Reply` (struct)
- `Delivery.Refusal.Reply.Body` (typealias)
- `Delivery.Refusal.Reply.Buffer` (typealias)
- `Delivery.Refusal.Reply.Failure` (typealias)
- `Delivery.Refusal.Reply.Input` (typealias)
- `Delivery.Refusal.Reply.Output` (typealias)

### Delivery_Dispatch

- `Delivery.Dispatch.Base` (struct)
- `Delivery.Dispatch.Base.Interface` (protocol)

### Delivery_QStash

- `Upstash.QStash.Messages.Program` (typealias)
- `Upstash.QStash.Unserved` (enum)

### Delivery_SQL

- `Delivery.Account.Record` (struct)
- `Delivery.Attempt.Record` (struct)
- `Delivery.Attempt.Spent` (struct)
- `Delivery.Message.Record` (struct)

### Delivery_Schema

- `Delivery_Schema` (enum)

### Delivery_Store

- `Delivery.Store` (struct)

### Delivery_Test_Support

- `Delivery.Laws` (enum)
- `Delivery.Laws.Violation` (struct)

## Operations

### `Delivery.Accounts`

- `open(owner:allowance:)`: `POST /`
- `renew(owner:)`: `PUT /`
- `limit(owner:allowance:)`: `PUT /`
- `usage(owner:from:to:)`: `GET /`
- `close(owner:)`: `DELETE /`

### `Delivery.Admission`

- `holder(token:)`
- `account(owner:)`

### `Delivery.Dispatch`

- `pass(limit:)`

### `Delivery.Messages`

- `publish(draft:)`
- `message(id:)`
- `cancel(id:)`
- `failed(limit:after:)`
- `resend(id:)`

### `Delivery.Queue`

- `lease(limit:excluding:)`
- `record(message:number:outcome:)`
- `purge(limit:)`

### `Delivery.Sender`

- `send(leased:)`

## Laws

- `Delivery.Laws.accounts(of:)`
- `Delivery.Laws.retention(of:)`
- `Delivery.Laws.violations(migrating:)`
- `Delivery.Laws.violations(of:)`
