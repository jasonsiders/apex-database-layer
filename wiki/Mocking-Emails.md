Using `DatabaseLayer.Emails`, you can test code that sends, renders, and reserves email without sending real email, and without depending on the org's email settings.

## Why Mock Emails?

Tests that send real email depend on the org they run in:

- Sends from Apex tests don't spend the org's daily email limits, but are checked against what's left of them. Once an org spends its daily limit, sends fail with `SINGLE_EMAIL_LIMIT_EXCEEDED` or `MASS_MAIL_LIMIT_EXCEEDED`.
- When the org's email deliverability is off, sends fail with `NO_SINGLE_MAIL_PERMISSION`, and `reserveSingleEmailCapacity` and `reserveMassEmailCapacity` throw a `System.NoAccessException`.
- With Enhanced Email, each send inserts `EmailMessage` records. A later insert of a setup object, ex: a `User`, in the same test fails with `MIXED_DML_OPERATION`, unless it's wrapped in `System.runAs`.
- When Compliance BCC is on, sends with Bcc addresses fail with `BCC_NOT_ALLOWED_IF_BCC_COMPLIANCE_ENABLED`.
- `sendDraftEmail` needs the _Draft Emails_ feature. Without it, it throws a `System.UnexpectedException` that no test can catch.
- Without Enhanced Email, a test has no records to query for what it sent. `Limits.getEmailInvocations()` only counts the calls.

`MockEmails` records what was sent, without sending it, and can simulate each of these failures on demand.

## Setting Up Mocks

First, ensure all email operations in the code path to be tested use `DatabaseLayer.Emails`. Standard `Messaging` calls **_cannot_** be mocked:

```apex
// Don't do this:
Messaging.sendEmail(emailsToSend);
// Do this instead:
DatabaseLayer.Emails.sendEmail(emailsToSend);
```

Next, call [`DatabaseLayer.useMocks()`](./The-DatabaseLayer-Class#usemocks) or [`DatabaseLayer.useMockEmails()`](./The-DatabaseLayer-Class#usemockemails) in your test. Once this is called, `DatabaseLayer.Emails` returns a [`MockEmails`](./The-MockEmails-Class) instance, and all email operations succeed until told to fail.

Finally, call the code you want to test, and check what was sent with [`MockDatabase.Emails.SENT`](./The-MockEmails.EmailHistory-Class):

```apex
@IsTest
static void shouldEmailContactWhenCaseCloses() {
    DatabaseLayer.useMocks();
    Contact contact = (Contact) new MockRecord(Contact.SObjectType)?.withId()?.toSObject();
    Case closedCase = (Case) new MockRecord(Case.SObjectType)
        ?.setField(Case.ContactId, contact?.Id)
        ?.withId()
        ?.toSObject();

    Test.startTest();
    CaseService.notifyClosed(closedCase);
    Test.stopTest();

    Assert.isTrue(MockDatabase.Emails.SENT.wasSentTo(contact?.Id), 'Did not email the contact');
}
```

## Checking What Was Sent

[`MockDatabase.Emails.SENT`](./The-MockEmails.EmailHistory-Class) records each email that `sendEmail` sent, in order:

```apex
// Every email that sent:
List<Messaging.Email> sent = MockDatabase.Emails.SENT.getAll();
// Single emails with the address in their To, Cc, or Bcc addresses, ignoring case:
List<Messaging.Email> sentToJane = MockDatabase.Emails.SENT.getSentTo('jdoe@example.com');
// Single emails to the target object, and mass emails that include it:
Boolean wasContactEmailed = MockDatabase.Emails.SENT.wasSentTo(contact?.Id);
```

Drafts sent with `sendDraftEmail` are recorded by their `EmailMessage` Id, with their result. Drafts don't need to exist, since the mock doesn't read them:

```apex
Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
DatabaseLayer.Emails.sendDraftEmail(new List<Id>{ draftId });
Assert.isTrue(MockDatabase.Emails.SENT.wasDraftSent(draftId), 'Did not send the draft');
```

To clear what was sent, call [`MockDatabase.Emails.eraseHistory()`](./The-MockDatabase-Class#emails). To also clear the failures and every other module's mock state, call [`MockDatabase.reset()`](./The-MockDatabase-Class#reset).

## Simulating Failures

If you want all email operations to fail, use the [`MockDatabase.Emails.shouldFail`](./The-MockDatabase-Class#emails) method. Failed sends respect the `allOrNothing` flag, like real ones:

```apex
DatabaseLayer.useMocks();
MockDatabase.Emails.shouldFail();
// allOrNothing = false: no error is thrown, but the result fails
List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emailsToSend, false);
System.debug(results?.get(0)?.isSuccess()); // > "false"
// allOrNothing = true (the default): an exception is thrown, and no emails are recorded
DatabaseLayer.Emails.sendEmail(emailsToSend);
// ! System.EmailException: SendEmail failed. First exception on row 0; first error: UNKNOWN_EXCEPTION, Failed by MockEmails.shouldFail(): []
```

If you want more advanced logic, or a specific error, use the [`MockDatabase.Emails.shouldFailIf`](./The-MockDatabase-Class#emails) method. This method accepts a [`MockEmails.ConditionalFailure`](./The-MockEmails.ConditionalFailure-Interface) object, which returns a `Messaging.SendEmailError` for each [attempt](./The-MockEmails.Attempt-Class) that should fail. Build the error with [`MockEmails.initError`](./The-MockEmails-Class#initerror).

This class fails every attempt with a given error:

```apex
@IsTest
public class EmailFailure implements MockEmails.ConditionalFailure {
	private Messaging.SendEmailError error;

	public EmailFailure(System.StatusCode statusCode, String message) {
		this.error = MockEmails.initError(statusCode, message);
	}

	public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
		return this.error;
	}
}
```

Use it to simulate an org whose email deliverability is off:

```apex
DatabaseLayer.useMocks();
EmailFailure noDeliverability = new EmailFailure(
	System.StatusCode.NO_SINGLE_MAIL_PERMISSION,
	'Single email is not enabled for your organization or profile.'
);
MockDatabase.Emails.shouldFailIf(noDeliverability);
```

Or an org that spent its daily limits:

```apex
DatabaseLayer.useMocks();
EmailFailure singleEmailLimit = new EmailFailure(System.StatusCode.SINGLE_EMAIL_LIMIT_EXCEEDED, 'Over the daily limit');
MockDatabase.Emails.shouldFailIf(singleEmailLimit);
```

To fail only some attempts, check the attempt's operation, email, or draft. This class fails only mass emails:

```apex
@IsTest
public class MassEmailLimit implements MockEmails.ConditionalFailure {
	public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
		if (attempt?.email instanceof Messaging.MassEmailMessage) {
			return MockEmails.initError(System.StatusCode.MASS_MAIL_LIMIT_EXCEEDED, 'Over the daily limit');
		} else {
			return null;
		}
	}
}
```

## Special Cases

### Rolling Back Savepoints

The platform never sends an email that a rollback undoes. To match it, set [`MockDatabase.Emails.resetOnRollback`](./The-MockDatabase-Class#savepoints-and-rollbacks) to `true` before setting the savepoint. Then a rollback to a mock savepoint removes the emails and draft results recorded after it. It's `false` by default until `v5.0.0`, so a rollback keeps them:

```apex
DatabaseLayer.useMocks();
MockDatabase.Emails.resetOnRollback = true;
System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
DatabaseLayer.Emails.sendEmail(emailsToSend);
DatabaseLayer.Dml.rollback(savepoint);
Assert.isTrue(MockDatabase.Emails.SENT.getAll().isEmpty(), 'Kept the emails');
```

### Reserving Capacity

By default, `reserveSingleEmailCapacity` and `reserveMassEmailCapacity` do nothing. When a failure returns an error for a reserve, it throws `System.HandledException: The daily limit for the org would be exceeded by this request`, whatever the error.

Real reserves also throw a `System.NoAccessException` when the org can't send email, but `MockEmails` can't throw that type. If your code handles both the same way, catch `Exception`, so that your tests cover the same path:

```apex
try {
    DatabaseLayer.Emails.reserveSingleEmailCapacity(contacts.size());
} catch (Exception error) {
    // Defer the emails to a later job
}
```

### Rendering Templates

`renderEmailTemplate` returns each body unchanged, since the mock doesn't read merge fields. `renderStoredEmailTemplate` returns a `Messaging.SingleEmailMessage` with the template Id, the `whoId` as its target object, and the `whatId`, but no subject or body.

When a failure returns an error, `renderEmailTemplate` fails every body in the call, and `renderStoredEmailTemplate` throws a `System.EmailTemplateRenderException`.
