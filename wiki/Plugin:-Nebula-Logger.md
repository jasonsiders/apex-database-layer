`DatabaseLayerLogger.Nebula` is a built-in [plugin](./The-Plugin-Framework) that logs details about your DML, email, and SOQL operations to _Nebula Logger_.

[Nebula Logger](https://github.com/jongpie/NebulaLogger/tree/main) is a popular logging framework for Salesforce. Like Apex Database Layer, it's free and open-source.

The logger calls Nebula through Nebula's `CallableLogger` class, so Apex Database Layer doesn't depend on Nebula. It works with both managed and unlocked installs of Nebula.

## Getting Started

### Prerequisites

- Apex Database Layer v4.5.0 or later, or v4.7.0 or later to log email operations
- Nebula Logger v4.14.10 or later, the first version with `CallableLogger`

If Nebula isn't installed, the logger writes one `WARN` message with `System.debug` when it starts, and logs nothing else.

### Setup

Create three `DatabaseLayerParameter__mdt` records:

| DeveloperName              | Value                        |
| -------------------------- | ---------------------------- |
| `DmlPreAndPostProcessor`   | `DatabaseLayerLogger.Nebula` |
| `EmailPreAndPostProcessor` | `DatabaseLayerLogger.Nebula` |
| `SoqlPreAndPostProcessor`  | `DatabaseLayerLogger.Nebula` |

To log only some kinds of operations, create only their records. To change the level of each entry, see the [`LoggerPreAndPostLevel` and `LoggerErrorLevel`](./DatabaseLayerParameter__mdt) parameters.

---

## Usage

Whenever a DML, email, or SOQL operation runs, the logger adds an entry to Nebula's log with the `apex-database-layer` _Log Entry Tag_.

The logger never saves the log. Its entries are saved with the rest of the transaction's entries, the next time your code calls `Logger.saveLog()`.

### DML Logging

Just before a DML operation is processed, the logger adds a `FINEST` entry summarizing the action that's about to take place:

- The operation and the serialized [`Dml.Request`](./The-Dml.Request-Class) are shown in the message body
- The records being operated on are shown in the `Related Records` tab

After a DML operation is processed, the logger adds another `FINEST` entry:

- The operation and the serialized [`Dml.Request`](./The-Dml.Request-Class) are shown in the message body
- The records that were operated on are shown in the `Related Records` tab
- The relevant database result objects (ex., `Database.SaveResult`) are shown in the `Related Records` tab. On Nebula versions without the [upstream change](#upstream-change-to-nebula), they're shown in the message body instead

If an exception is thrown during a DML operation, the logger adds an `ERROR` entry:

- The operation, the `Exception` message, and the serialized [`Dml.Request`](./The-Dml.Request-Class) are shown in the message body
- The `Exception` details are shown in the entry's exception fields
- The records that were operated on are shown in the `Related Records` tab

### Email Logging

Just before an email operation is processed, the logger adds a `FINEST` entry. The operation and the serialized [`Emails.Request`](./The-Emails.Request-Class) are shown in the message body.

After an email operation is processed, the logger adds another `FINEST` entry:

- The operation and the serialized [`Emails.Request`](./The-Emails.Request-Class) are shown in the message body
- The serialized results (ex., [`Emails.SendEmailResult`](./The-Emails.SendEmailResult-Class)) are shown in the message body. They're never shown in the `Related Records` tab, since Nebula only attaches `Database` result objects there
- Bodies and attachments are left out. A rendered body shows its `abbreviatedBody`, and a rendered email from `renderStoredEmailTemplate` shows its [`Emails.Message`](./The-Emails.Message-Class) summary

If an exception is thrown during an email operation, the logger adds an `ERROR` entry:

- The operation, the `Exception` message, and the serialized [`Emails.Request`](./The-Emails.Request-Class) are shown in the message body
- The `Exception` details are shown in the entry's exception fields

### SOQL Logging

Just before a SOQL operation is processed, the logger adds a `FINEST` entry. The text of the query is shown in the message body.

After a SOQL operation is processed, the logger adds another `FINEST` entry:

- The text of the query is shown in the message body
- The resulting SObject records are shown in the `Related Records` tab
    - Note: Other query operations (ex., `getCursor`, `countQuery`) that do _not_ output SObjects show their results in the message body instead

If an exception is thrown during a SOQL operation, the logger adds an `ERROR` entry:

- The text of the query and the `Exception` message are shown in the message body
- The `Exception` details are shown in the entry's exception fields

### Considerations

#### Upstream change to Nebula

[jongpie/NebulaLogger#1037](https://github.com/jongpie/NebulaLogger/pull/1037) adds two features to `CallableLogger`: an `ignoreOrigin` action, and a `databaseResultList` argument. The logger checks for them at runtime, so it needs no setup either way. Until your Nebula version includes them:

- Database result objects are shown in the message body, instead of the `Related Records` tab
- Each entry's origin shows one of the framework's classes, instead of the code that called it. On Nebula v4.18.1 or later, set the `Value__c` of Nebula's `LoggerParameter.IgnoredApexOrigins` record to a JSON array of the framework's classes:

```json
["DatabaseLayer", "DatabaseLayerLogger", "Dml", "Emails", "MockDml", "MockEmails", "MockRecord", "MockSoql", "Soql"]
```

#### Entries Nebula doesn't save

Nebula drops entries below each user's Nebula logging level, but the logger builds each entry, serialized request included, before Nebula sees it. To skip that work on every operation, set `LoggerPreAndPostLevel` to a level Nebula saves for your users, or to `NONE`.

---

## Migrating From The `plugin-nebula-logger` Package

Earlier versions logged to Nebula through a separate `plugin-nebula-logger` package. That package is deprecated, and won't get new versions. To switch to the built-in logger:

1. Upgrade Apex Database Layer to v4.5.0 or later.
2. Uninstall the `plugin-nebula-logger` package. This also deletes the two `DatabaseLayerParameter__mdt` records it installed.
3. Create the records in [Setup](#setup).

> **Note:** Apex Database Layer v4.0.0 through v4.4.1 don't load plugins outside of Apex tests, so the plugin package logs nothing on those versions. Upgrade to v4.5.0 or later either way.

To keep using the plugin, install its last version, `plugin-nebula-logger@1.1.0-1`:

```sh
sf package install --package 04tDn0000011P8XIAU --wait 10
```

Its source code is at the [`plugin-nebula/v1.1.0`](https://github.com/jasonsiders/apex-database-layer/tree/plugin-nebula/v1.1.0/plugins/nebula-logger) tag.
