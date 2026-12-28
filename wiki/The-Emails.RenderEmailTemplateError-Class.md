Represents one merge error in a body that [`renderEmailTemplate`](./The-Emails-Class#renderemailtemplate) failed to merge.

This class wraps `Messaging.RenderEmailTemplateError`, which tests can't build. Read it from [`Emails.RenderEmailTemplateBodyResult.getErrors()`](./The-Emails.RenderEmailTemplateBodyResult-Class#geterrors).

An unknown merge field renders as empty text, without an error. Malformed expressions, ex: `{!1/0}`, return an error.

## Properties

| Property Name | Data Type         | Details                                                     |
| ------------- | ----------------- | ----------------------------------------------------------- |
| fieldName     | String            | The merge field that failed. Read-only.                     |
| message       | String            | What went wrong. Read-only.                                 |
| offset        | Integer           | Where the failed merge field starts in the body. Read-only. |
| statusCode    | System.StatusCode | The error's code. Read-only.                                |

Errors from [`MockEmails`](./The-MockEmails-Class) copy the `message` and `statusCode` of the [`MockEmails.ConditionalFailure`](./The-MockEmails.ConditionalFailure-Interface)'s error. Their `fieldName` and `offset` are `null`.

## Methods

### `getFieldName`

Returns the merge field that failed.

- `String getFieldName()`

### `getMessage`

Returns what went wrong.

- `String getMessage()`

### `getOffset`

Returns where the failed merge field starts in the body.

- `Integer getOffset()`

### `getStatusCode`

Returns the error's code.

- `System.StatusCode getStatusCode()`

### `toMessagingType`

Returns the underlying native `Messaging.RenderEmailTemplateError` instance. Errors from [`MockEmails`](./The-MockEmails-Class) have no native instance, so this returns `null`.

- `Messaging.RenderEmailTemplateError toMessagingType()`

## Example

```apex
List<String> bodies = new List<String>{ 'Total: {!1/0}' };
List<Emails.RenderEmailTemplateBodyResult> results = DatabaseLayer.Emails.renderEmailTemplate(contactId, null, bodies);
for (Emails.RenderEmailTemplateError error : results?.get(0)?.getErrors()) {
    System.debug(error.getFieldName() + ' at ' + error.getOffset() + ': ' + error.getMessage());
}
```
