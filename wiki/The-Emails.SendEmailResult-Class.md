Represents the result of sending one email, or one draft.

This class wraps `Messaging.SendEmailResult`, whose errors tests can't set. [`sendEmail`](./The-Emails-Class#sendemail) and [`sendEmailMessage`](./The-Emails-Class#sendemailmessage) return one result per email or draft, in the same order as their input.

## Properties

| Property Name | Data Type                            | Details                                              |
| ------------- | ------------------------------------ | ---------------------------------------------------- |
| errors        | List&lt;Messaging.SendEmailError&gt; | Why the email failed. Empty when it sent. Read-only. |
| success       | Boolean                              | Indicates whether the email sent. Read-only.         |

## Methods

### `getErrors`

Returns why the email failed. The list is empty when the email sent.

- `List<Messaging.SendEmailError> getErrors()`

```apex
for (Messaging.SendEmailError error : result.getErrors()) {
    System.debug(error.getStatusCode() + ': ' + error.getMessage());
}
```

### `isSuccess`

Returns whether the email sent.

- `Boolean isSuccess()`

```apex
if (result?.isSuccess()) {
    System.debug('Email sent');
}
```

### `toMessagingType`

Returns the underlying native `Messaging.SendEmailResult` instance. Results from [`MockEmails`](./The-MockEmails-Class) have no native instance, so this returns `null`.

- `Messaging.SendEmailResult toMessagingType()`

```apex
Messaging.SendEmailResult nativeResult = result?.toMessagingType();
```

## Example

```apex
List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emailsToSend, false);
for (Integer index = 0; index < results.size(); index++) {
    Emails.SendEmailResult result = results.get(index);
    if (!result.isSuccess()) {
        System.debug('Email #' + index + ' failed: ' + result.getErrors());
    }
}
```
