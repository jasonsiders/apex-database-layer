Represents the result of merging one body in a [`renderEmailTemplate`](./The-Emails-Class#renderemailtemplate) call.

This class wraps `Messaging.RenderEmailTemplateBodyResult`, which tests can't build. `renderEmailTemplate` returns one result per body, in the same order as the bodies.

The merged body is `transient`, so a JSON-serialized result, ex: in a [built-in logger](./The-Plugin-Framework#built-in-loggers)'s entry, includes `abbreviatedBody` but not `mergedBody`. Apex code still reads `mergedBody` in full.

## Properties

| Property Name   | Data Type                                                                                  | Details                                                                |
| --------------- | ------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------- |
| abbreviatedBody | String                                                                                     | The first 255 characters of the merged body. Read-only.                |
| errors          | List&lt;[Emails.RenderEmailTemplateError](./The-Emails.RenderEmailTemplateError-Class)&gt; | The body's merge errors. `null` when the body merged. Read-only.       |
| mergedBody      | String                                                                                     | The body, with its merge fields replaced. Left out of JSON. Read-only. |
| success         | Boolean                                                                                    | Indicates whether the body merged. Read-only.                          |

## Methods

### `getErrors`

Returns the body's merge errors. Like `Messaging`, this returns `null`, not an empty list, when the body merged.

- `List<Emails.RenderEmailTemplateError> getErrors()`

```apex
for (Emails.RenderEmailTemplateError error : result.getErrors() ?? new List<Emails.RenderEmailTemplateError>{}) {
    System.debug(error.getStatusCode() + ': ' + error.getMessage());
}
```

### `getMergedBody`

Returns the body, with its merge fields replaced.

- `String getMergedBody()`

```apex
String mergedBody = result?.getMergedBody();
```

### `getSuccess`

Returns whether the body merged. An unknown merge field renders as empty text, and the body still succeeds.

- `Boolean getSuccess()`

```apex
if (result?.getSuccess()) {
    System.debug('Merged: ' + result.getMergedBody());
}
```

### `toMessagingType`

Returns the underlying native `Messaging.RenderEmailTemplateBodyResult` instance. Results from [`MockEmails`](./The-MockEmails-Class) have no native instance, so this returns `null`.

- `Messaging.RenderEmailTemplateBodyResult toMessagingType()`

```apex
Messaging.RenderEmailTemplateBodyResult nativeResult = result?.toMessagingType();
```

## Example

```apex
List<String> bodies = new List<String>{ 'Hi {!Contact.FirstName}', 'Your case is {!Case.CaseNumber}' };
List<Emails.RenderEmailTemplateBodyResult> results = DatabaseLayer.Emails.renderEmailTemplate(contactId, caseId, bodies);
for (Emails.RenderEmailTemplateBodyResult result : results) {
    if (result.getSuccess()) {
        System.debug(result.getMergedBody());
    } else {
        System.debug('Errors: ' + result.getErrors());
    }
}
```
