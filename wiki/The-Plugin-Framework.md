Apex Database Layer includes a mechanism to inject custom logic, or "plugins" in certain corners of the application. Use this plugin framework to make the framework your own!

> 💡 _Have an idea for a new plugin? Create an [issue](https://github.com/jasonsiders/apex-database-layer/issues/new)._

## How It Works

The framework reads configuration from the `DatabaseLayerParameter__mdt` custom metadata type. Each record represents a single named parameter, identified by its `DeveloperName`, with a string `Value__c` field.

> _**Note**: This object is **optional** — you do not need to create any records to enable the framework's core functionality._

To configure a plugin, create a `DatabaseLayerParameter__mdt` record whose `DeveloperName` matches the parameter name for that plugin, and set `Value__c` to the fully-qualified Apex class name that implements the plugin interface.

For the full list of supported parameter names and what they configure, see [DatabaseLayerParameter\_\_mdt Parameters](./DatabaseLayerParameter__mdt).

## Currently Supported Plugins

- [Dml.PreAndPostProcessor](./Plugin:-Dml.PreAndPostProcessor): Defines logic to be run immediately before and/or immediately after a DML operation. Use this plugin for specialized logic, like logging, for example.

- [Soql.PreAndPostProcessor](./Plugin:-Soql.PreAndPostProcessor): Defines logic to be run immediately before and/or immediately after a SOQL operation. Use this plugin for specialized logic, like logging, for example.

> _**Note**: Apex Database Layer v4.0.0 through v4.4.1 don't load plugins outside of Apex tests. Use v4.5.0 or later._

## Built-in Loggers

The framework includes two plugins that log each DML and SOQL operation. Both implement `Dml.PreAndPostProcessor` and `Soql.PreAndPostProcessor`. Neither runs by default: to use one, set the `Value__c` of the `DmlPreAndPostProcessor` and/or `SoqlPreAndPostProcessor` parameter to its name.

| Logger        | `Value__c`                        | Logs to                                                                                 |
| ------------- | --------------------------------- | --------------------------------------------------------------------------------------- |
| Debug logger  | `DatabaseLayerUtils.DebugLogger`  | `System.debug`                                                                          |
| Nebula Logger | `DatabaseLayerUtils.NebulaLogger` | [Nebula Logger](./Plugin:-Nebula-Logger), or `System.debug` when Nebula isn't installed |

Each logger writes an entry just before and just after each operation, and another when an operation fails:

- DML entries show the operation, ex: `DML: Processed UPDATE`, and the serialized [`Dml.Request`](./The-Dml.Request-Class)
- SOQL entries show the operation, ex: `SOQL: Processed QUERY`, and the text of the query
- Entries for a failed operation also show the `Exception`

The debug logger also writes the records each operation used, and any database result objects (ex., `Database.SaveResult`), into the message.

Before and after entries use the `FINEST` level, and entries for a failed operation use `ERROR`. To change them, see the [`LoggerPreAndPostLevel` and `LoggerErrorLevel`](./DatabaseLayerParameter__mdt) parameters. `System.debug` output at `FINEST` only shows in debug logs whose Apex Code level is `FINEST`.

The debug logger serializes every record into its messages, even when no debug log is recording. On large DML operations or queries, this can use up the heap limit. Turn it on while debugging, rather than leaving it on for bulk jobs, or set `LoggerPreAndPostLevel` to `NONE` to keep only operations that throw. DML with `allOrNone` set to `false` doesn't throw when some records fail, so those failures only show in after entries.

To log somewhere else, write your own plugin. With the unlocked package, you can also extend `DatabaseLayerUtils.DebugLogger` and override its `writeEntry` method. The managed package doesn't expose that class.
