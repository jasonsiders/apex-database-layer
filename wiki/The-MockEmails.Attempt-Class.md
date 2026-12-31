Represents one email, draft, reserve, or render that a [`MockEmails.ConditionalFailure`](./The-MockEmails.ConditionalFailure-Interface) can fail.

This type cannot be manually constructed, and all of its properties are read-only. [`MockEmails`](./The-MockEmails-Class) builds the attempts, and passes each one to every failure in [`MockDatabase.Emails.FAILURES`](./The-MockDatabase-Class#emails):

| Operation                                                      | Attempts                     |
| -------------------------------------------------------------- | ---------------------------- |
| `SEND_EMAIL`                                                   | One per email                |
| `SEND_DRAFT_EMAIL`                                             | One per draft                |
| `RENDER_EMAIL_TEMPLATE`                                        | One per call, for all bodies |
| `RENDER_STORED_EMAIL_TEMPLATE`                                 | One per call                 |
| `RESERVE_MASS_EMAIL_CAPACITY`, `RESERVE_SINGLE_EMAIL_CAPACITY` | One per call                 |

## Properties

| Property Name | Data Type                                    | Details                                                                                                                                                           |
| ------------- | -------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| email         | Messaging.Email                              | The email being sent. Only present in a `SEND_EMAIL` operation. Cast it to `Messaging.SingleEmailMessage` or `Messaging.MassEmailMessage` to read its recipients. |
| draftId       | Id                                           | The draft being sent. Only present in a `SEND_DRAFT_EMAIL` operation.                                                                                             |
| request       | [Emails.Request](./The-Emails.Request-Class) | The operation's request, ex: to check its `operation`, or its parameters. This is always present.                                                                 |

## Example

```apex
public class FailLargeReserves implements MockEmails.ConditionalFailure {
	public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
		Integer amountReserved = attempt?.request?.amountReserved ?? 0;
		if (amountReserved > 1000) {
			return MockEmails.initError(System.StatusCode.SINGLE_EMAIL_LIMIT_EXCEEDED, 'Over the daily limit');
		} else {
			return null;
		}
	}
}
```
