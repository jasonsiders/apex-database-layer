Enumerates the email operations that the framework runs. The framework uses this in the [`Emails.Request`](./The-Emails.Request-Class) class, which [plugins](./Plugin:-Emails.PreAndPostProcessor) and the [`MockEmails.ConditionalFailure`](./The-MockEmails.ConditionalFailure-Interface) interface receive, to determine what type of operation is being processed.

Example:

```apex
public class FailMassEmails implements MockEmails.ConditionalFailure {
	public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
		// Fail mass email reserves:
		if (attempt?.request?.operation == Emails.Operation.RESERVE_MASS_EMAIL_CAPACITY) {
			return MockEmails.initError(System.StatusCode.MASS_MAIL_LIMIT_EXCEEDED, 'Over the daily limit');
		} else {
			return null;
		}
	}
}
```

## Values

| Value                           | Method                                                                        |
| ------------------------------- | ----------------------------------------------------------------------------- |
| `RENDER_EMAIL_TEMPLATE`         | [`renderEmailTemplate`](./The-Emails-Class#renderemailtemplate)               |
| `RENDER_STORED_EMAIL_TEMPLATE`  | [`renderStoredEmailTemplate`](./The-Emails-Class#renderstoredemailtemplate)   |
| `RESERVE_MASS_EMAIL_CAPACITY`   | [`reserveMassEmailCapacity`](./The-Emails-Class#reservemassemailcapacity)     |
| `RESERVE_SINGLE_EMAIL_CAPACITY` | [`reserveSingleEmailCapacity`](./The-Emails-Class#reservesingleemailcapacity) |
| `SEND_EMAIL`                    | [`sendEmail`](./The-Emails-Class#sendemail)                                   |
| `SEND_EMAIL_MESSAGE`            | [`sendEmailMessage`](./The-Emails-Class#sendemailmessage)                     |

[`extractInboundEmail`](./The-Emails-Class#extractinboundemail) isn't an operation, since it parses in memory and spends no limits.
