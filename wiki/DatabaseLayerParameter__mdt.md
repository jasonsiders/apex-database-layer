The `DatabaseLayerParameter__mdt` custom metadata type provides optional named configuration parameters for the Apex Database Layer framework. Each record represents a single parameter, identified by its `DeveloperName`, with a string `Value__c` field.

> _**Note**: This object is **optional** - you do not need to create any records to enable the framework's core functionality._

## Fields

| Field             | API Name         | Type                  | Description                                                     |
| ----------------- | ---------------- | --------------------- | --------------------------------------------------------------- |
| **Label**         | `MasterLabel`    | Text                  | A human-readable label for this parameter record                |
| **DeveloperName** | `DeveloperName`  | Text                  | The unique name used by the framework to look up this parameter |
| **Value**         | `Value__c`       | Text (255)            | The string value for this parameter (e.g., an Apex class name)  |
| **Description**   | `Description__c` | Long Text Area (1000) | An optional description of what this parameter controls         |

## Available Parameters

The following parameters are recognized by the framework. Any other `DeveloperName` values are ignored.

### `DmlPreAndPostProcessor`

|                   |                                                                                                                   |
| ----------------- | ----------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Registers a plugin to run before and after every DML operation                                                    |
| **Value**         | Fully-qualified Apex class name implementing [`Dml.PreAndPostProcessor`](./The-Dml.PreAndPostProcessor-Interface) |
| **Example Value** | `MyDmlLogger`, or a [built-in logger](./The-Plugin-Framework#built-in-loggers): `DatabaseLayerLogger.DebugOnly`   |

See [Plugin: Dml.PreAndPostProcessor](./Plugin:-Dml.PreAndPostProcessor) for full setup instructions.

### `EmailPreAndPostProcessor`

|                   |                                                                                                                         |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Registers a plugin to run before and after every email operation                                                        |
| **Value**         | Fully-qualified Apex class name implementing [`Emails.PreAndPostProcessor`](./The-Emails.PreAndPostProcessor-Interface) |
| **Example Value** | `MyEmailLogger`, or a [built-in logger](./The-Plugin-Framework#built-in-loggers): `DatabaseLayerLogger.DebugOnly`       |

See [Plugin: Emails.PreAndPostProcessor](./Plugin:-Emails.PreAndPostProcessor) for full setup instructions.

### `SoqlPreAndPostProcessor`

|                   |                                                                                                                     |
| ----------------- | ------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Registers a plugin to run before and after every SOQL operation                                                     |
| **Value**         | Fully-qualified Apex class name implementing [`Soql.PreAndPostProcessor`](./The-Soql.PreAndPostProcessor-Interface) |
| **Example Value** | `MySoqlLogger`, or a [built-in logger](./The-Plugin-Framework#built-in-loggers): `DatabaseLayerLogger.DebugOnly`    |

See [Plugin: Soql.PreAndPostProcessor](./Plugin:-Soql.PreAndPostProcessor) for full setup instructions.

### `LoggerPreAndPostLevel`

|                   |                                                                                                                                     |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Sets the level of the entries the [built-in loggers](./The-Plugin-Framework#built-in-loggers) write before and after each operation |
| **Value**         | A `System.LoggingLevel` name, in any case, ex: `DEBUG`. Any other value, or no record, uses `FINEST`                                |
| **Example Value** | `DEBUG`                                                                                                                             |

### `LoggerErrorLevel`

|                   |                                                                                                                             |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Sets the level of the entries the [built-in loggers](./The-Plugin-Framework#built-in-loggers) write when an operation fails |
| **Value**         | A `System.LoggingLevel` name, in any case, ex: `WARN`. Any other value, or no record, uses `ERROR`                          |
| **Example Value** | `WARN`                                                                                                                      |

### `InvocableSoqlSystemMode`

|                   |                                                                                                                      |
| ----------------- | -------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Allows the [SOQL flow action](./Performing-SOQL-in-Flow)'s `SYSTEM_MODE`, which ignores object and field permissions |
| **Value**         | `true` to allow `SYSTEM_MODE`. Any other value, or no record, fails any interview that asks for it                   |
| **Example Value** | `true`                                                                                                               |

> _**Warning**: Anyone with access to the `InvocableSoql` Apex class can call the action through the REST API and choose the query. With this parameter on, they can read any field on the records they can see._

### `InvocableSoqlSystemModeWithoutSharing`

|                   |                                                                                                                                                                           |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Makes the [SOQL flow action](./Performing-SOQL-in-Flow)'s `SYSTEM_MODE` ignore sharing, like Get Records. Needs [`InvocableSoqlSystemMode`](#invocablesoqlsystemmode) too |
| **Value**         | `true` to ignore sharing. Any other value, or no record, applies sharing                                                                                                  |
| **Example Value** | `true`                                                                                                                                                                    |

> _**Warning**: Anyone with access to the `InvocableSoql` Apex class can call the action through the REST API and choose the query. With this parameter on, they can read any record in the org._

### `InvocableDmlSystemMode`

|                   |                                                                                                                    |
| ----------------- | ------------------------------------------------------------------------------------------------------------------ |
| **Purpose**       | Allows the [DML flow actions](./Performing-DML-in-Flow)' `SYSTEM_MODE`, which ignores object and field permissions |
| **Value**         | `true` to allow `SYSTEM_MODE`. Any other value, or no record, fails any call that asks for it                      |
| **Example Value** | `true`                                                                                                             |

> _**Warning**: Anyone with access to an `InvocableDml` Apex class can call its action through the REST API and choose the records. With this parameter on, they can write any field on the records they can access._

### `InvocableDmlSystemModeWithoutSharing`

|                   |                                                                                                                                                                                              |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Makes the [DML flow actions](./Performing-DML-in-Flow)' `SYSTEM_MODE` ignore sharing, like Create, Update, and Delete Records. Needs [`InvocableDmlSystemMode`](#invocabledmlsystemmode) too |
| **Value**         | `true` to ignore sharing. Any other value, or no record, applies sharing                                                                                                                     |
| **Example Value** | `true`                                                                                                                                                                                       |

> _**Warning**: Anyone with access to an `InvocableDml` Apex class can call its action through the REST API and choose the records. With this parameter on, they can change any record in the org._

### `SoqlQuoteAllStrings`

|                   |                                                                                                                                                   |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Purpose**       | Makes [`Soql.Condition`](./The-Soql.Condition-Class) quote every String value except a bind, ex: `:name`. The next major version does this always |
| **Value**         | `true` to quote. Any other value, or no record, keeps Strings that look like date literals or DateTimes unquoted                                  |
| **Example Value** | `true`                                                                                                                                            |

Before turning it on, pass those values as types instead of Strings: a [`Soql.DateLiteral`](./The-Soql.DateLiteral-Enum), a [`Soql.RelativeDateLiteral`](./The-Soql.RelativeDateLiteral-Class), or a `DateTime`.

## How Parameters Are Loaded

The framework queries the parameters the first time it reads one, and caches them for the rest of the transaction. The query leaves out long text fields, so it doesn't count against SOQL limits.

To re-read parameters after mocking them in a test (e.g., after calling `MockDatabase.Cmdt.mock()`), call `DatabaseLayer.Plugins.init()` to flush the cache and reload.

## Testing With Parameters

Use [`DatabaseLayerTestUtils.initDmlAndSoqlPlugins`](./The-DatabaseLayerTestUtils-Class) to mock both plugin parameters in a single call:

```apex
@IsTest
static void myTest() {
    DatabaseLayerTestUtils.initDmlAndSoqlPlugins('MyPluginClassName');
    // ... test logic
}
```

Use [`DatabaseLayerTestUtils.initEmailPlugin`](./The-DatabaseLayerTestUtils-Class#initemailplugin) to mock the email plugin parameter:

```apex
DatabaseLayerTestUtils.initEmailPlugin('MyPluginClassName');
```

To mock individual parameters, use `MockDatabase.Cmdt` directly:

```apex
DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
    DeveloperName = 'DmlPreAndPostProcessor',
    Value__c = 'MyDmlPlugin'
);
MockDatabase.Cmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);
DatabaseLayer.Plugins.init();
```
