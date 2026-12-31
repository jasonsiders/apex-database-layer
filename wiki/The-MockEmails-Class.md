The `MockEmails` class mocks email operations in Apex tests. It extends the [`Emails`](./The-Emails-Class) class.

When `DatabaseLayer.useMocks()` or `DatabaseLayer.useMockEmails()` is called, `DatabaseLayer.Emails` returns a `MockEmails` instance. Its methods record what was sent in [`MockDatabase.Emails`](./The-MockDatabase-Class#emails), instead of sending it, and succeed by default. Use `MockDatabase.Emails` to make them fail.

```apex
@IsTest
static void shouldSendReceipt() {
    DatabaseLayer.useMocks();

    Test.startTest();
    ReceiptService.sendReceipt('jdoe@example.com');
    Test.stopTest();

    Assert.isTrue(MockDatabase.Emails.SENT.wasSentTo('jdoe@example.com'), 'Did not send the receipt');
}
```

The `MockEmails` class is only available in test contexts (`@IsTest`). For examples of using `MockEmails` in tests, see [Mocking Emails](./Mocking-Emails).

## Properties

| Property Name | Data Type                                                                                  | Details                                                                                                                                                                                                |
| ------------- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| FAILURES      | List&lt;[MockEmails.ConditionalFailure](./The-MockEmails.ConditionalFailure-Interface)&gt; | Checked against every [attempt](./The-MockEmails.Attempt-Class), in order. The first one that returns an error fails the attempt. Deprecated: use `MockDatabase.Emails.FAILURES`. Removed in `v5.0.0`. |
| SENT          | [MockEmails.EmailHistory](./The-MockEmails.EmailHistory-Class)                             | Records every email and draft that sent, and each draft's result. Deprecated: use `MockDatabase.Emails.SENT`. Removed in `v5.0.0`.                                                                     |

## Behavior

`MockEmails` inherits all of the same methods as its parent `Emails` class, documented [here](./The-Emails-Class#mockable-methods). However, these methods do **not** send or render email:

- **`sendEmail`** records each email that sent in `MockDatabase.Emails.SENT`. With `allOrNothing` set to `true`, a failed email throws a `System.EmailException` worded like the platform's, ex: `SendEmail failed. First exception on row 0; first error: UNKNOWN_EXCEPTION, Failed by MockEmails.shouldFail(): []`, and no emails are recorded. With `allOrNothing` set to `false`, failed emails come back in their results, and only the emails that sent are recorded.
- **`sendDraftEmail`** works the same way, and records each draft's result, including failed ones. It works without the _Draft Emails_ feature.
- **`reserveMassEmailCapacity`** and **`reserveSingleEmailCapacity`** do nothing. A failed reserve throws `System.HandledException: The daily limit for the org would be exceeded by this request`. `MockEmails` can't throw the `System.NoAccessException` the platform throws when the org can't send email, since Apex can't throw it outside of Visualforce and Aura. See [Reserving Capacity](./The-Emails-Class#reserving-capacity).
- **`renderEmailTemplate`** returns each body unchanged, since the mock doesn't read merge fields. A failed render fails every body, each with one [`Emails.RenderEmailTemplateError`](./The-Emails.RenderEmailTemplateError-Class). Like the platform, more than 10 bodies throws `System.EmailTemplateRenderException: LIMIT_EXCEEDED: Too many template bodies for request.`
- **`renderStoredEmailTemplate`** returns a `Messaging.SingleEmailMessage` with the template Id, the `whoId` as its target object, and the `whatId`. It has no subject or body. A failed render throws a `System.EmailTemplateRenderException`, ex: `UNKNOWN_EXCEPTION: Failed by MockEmails.shouldFail()`. Like the platform, it also throws one with `INVALID_ID_FIELD` when the template Id isn't an `EmailTemplate` Id, including `null`, or when the `whoId` or `whatId` isn't `null` or an Id.
- **`extractInboundEmail`** calls the real `Messaging.extractInboundEmail` method, since it spends no limits and doesn't depend on the org's settings.
- **Results** have no native `Messaging` object, so their `toMessagingType()` methods return `null`.
- **A `null` list** passed to `sendEmail` or `sendDraftEmail` throws `System.IllegalArgumentException: null is not a valid list.`, as the platform does.
- **Limits**: mock operations spend no email invocations or SOQL queries, but are still checked against the transaction's real usage. Once [`MockDatabase.Limits`](./The-MockDatabase-Class#limits) simulates limits, they're checked against simulated usage instead, and add to it. See [`DatabaseLayer.LimitException`](./The-DatabaseLayer.LimitException-Class#mocks).
- **Rollbacks** to a mock savepoint keep the emails and draft results recorded after it, unless [`MockDatabase.Emails.resetOnRollback`](./The-MockDatabase-Class#savepoints-and-rollbacks) is `true`.
- **Plugins** run around mock operations, as they do around real ones.

## Methods

### `eraseHistory`

> **Deprecated:** Use [`MockDatabase.Emails.eraseHistory()`](./The-MockDatabase-Class#emails) instead. This method will be removed in `v5.0.0`.

Clears every email and draft recorded in `MockDatabase.Emails.SENT`.

- `static void eraseHistory()`

```apex
DatabaseLayer.useMocks();
DatabaseLayer.Emails.sendEmail(emailsToSend);
MockDatabase.Emails.eraseHistory();
Assert.isTrue(MockDatabase.Emails.SENT.getAll().isEmpty(), 'Did not erase history');
```

### `initError`

Builds a `Messaging.SendEmailError`, which has no public constructor, for a [`MockEmails.ConditionalFailure`](./The-MockEmails.ConditionalFailure-Interface) to return.

- `static Messaging.SendEmailError initError(System.StatusCode statusCode, String message)`

```apex
Messaging.SendEmailError error = MockEmails.initError(
    System.StatusCode.NO_SINGLE_MAIL_PERMISSION,
    'Single email is not enabled for your organization or profile.'
);
```

### `shouldFail`

> **Deprecated:** Use [`MockDatabase.Emails.shouldFail()`](./The-MockDatabase-Class#emails) instead. This method will be removed in `v5.0.0`.

Replaces any other failures, so every email operation fails with an `UNKNOWN_EXCEPTION` error.

- `static void shouldFail()`

```apex
DatabaseLayer.useMocks();
MockDatabase.Emails.shouldFail();
DatabaseLayer.Emails.sendEmail(emailsToSend);
// ! System.EmailException
```

### `shouldFailIf`

> **Deprecated:** Use [`MockDatabase.Emails.shouldFailIf()`](./The-MockDatabase-Class#emails) instead. This method will be removed in `v5.0.0`.

Adds a [`MockEmails.ConditionalFailure`](./The-MockEmails.ConditionalFailure-Interface), which determines if subsequent email operations should fail.

- `static void shouldFailIf(MockEmails.ConditionalFailure failure)`

```apex
DatabaseLayer.useMocks();
// Let's say this object fails every email sent to a given address:
MockEmails.ConditionalFailure failure = new FailAddress('bounce@example.com');
MockDatabase.Emails.shouldFailIf(failure);
```

### `shouldSucceed`

> **Deprecated:** Use [`MockDatabase.Emails.shouldSucceed()`](./The-MockDatabase-Class#emails) instead. This method will be removed in `v5.0.0`.

Clears all failures in `MockDatabase.Emails.FAILURES`. All subsequent email operations succeed.

- `static void shouldSucceed()`

```apex
DatabaseLayer.useMocks();
MockDatabase.Emails.shouldFail();
// This fails:
List<Emails.SendEmailResult> failedResults = DatabaseLayer.Emails.sendEmail(emailsToSend, false);
// Now, remove the failure. This succeeds:
MockDatabase.Emails.shouldSucceed();
List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emailsToSend, false);
```

## Read More

- [Mocking Emails](./Mocking-Emails) - Guide for using MockEmails in tests
- [MockEmails.ConditionalFailure](./The-MockEmails.ConditionalFailure-Interface) - Interface for failing some attempts
- [MockEmails.EmailHistory](./The-MockEmails.EmailHistory-Class) - What was sent
- [MockDatabase](./The-MockDatabase-Class#emails) - Sent emails, failures, and rollback behavior
