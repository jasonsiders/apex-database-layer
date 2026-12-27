This interface defines logic to be run before/after email operations, as well as when an exception is thrown during an email operation. You can use this for logging, or other specialized use cases.

All interface methods include an `Emails.Request` object. This object includes contextual information about the operation to be processed. See the [`Emails.Request`](./The-Emails.Request-Class) class for the full list of parameters.

Read more about how this plugin works [**here**](./Plugin:-Emails.PreAndPostProcessor).

Example:

```apex
public class MyEmailPlugin implements Emails.PreAndPostProcessor {
	// This sample PreAndPostProcessor logs email operations, using System.debug:
	public void processPreEmail(Emails.Request request) {
		System.debug('About to process ' + request?.operation);
	}

	public void processPostEmail(Emails.Request request, Object results) {
		if (request?.operation == Emails.Operation.SEND_EMAIL) {
			List<Emails.SendEmailResult> sendResults = (List<Emails.SendEmailResult>) results;
			for (Emails.SendEmailResult result : sendResults) {
				System.debug('Sent: ' + result?.isSuccess() + '. Errors: ' + result?.getErrors());
			}
		}
	}

	public void processEmailError(Emails.Request request, Exception error) {
		System.debug(System.LoggingLevel.ERROR, request?.operation + ' error: ' + error);
	}
}
```

## Methods

### `processEmailError`

Defines logic to run when an exception is thrown during an email operation, including a [`DatabaseLayer.LimitException`](./The-DatabaseLayer.LimitException-Class) thrown before the operation runs.

Once this method runs, the framework will re-throw the Exception. If this is not desired, wrap your email operation in a `try/catch` block. You cannot do this from within the interface itself.

Note: This method does not handle sends with `allOrNothing` set to `false`, since failures there do not yield an Exception. To handle these, use the `processPostEmail` method and the `isSuccess()` method on the [`Emails.SendEmailResult`](./The-Emails.SendEmailResult-Class) objects.

Note: Without the _Draft Emails_ feature, `sendEmailMessage` throws a `System.UnexpectedException` that Apex can't catch, so this method isn't called. See [`sendEmailMessage`](./The-Emails-Class#sendemailmessage).

- `void processEmailError(Emails.Request request, Exception error)`

### `processPreEmail`

Defines logic to be run immediately before an email operation.

- `void processPreEmail(Emails.Request request)`

### `processPostEmail`

Defines logic to be run immediately after an email operation.

Note: This method is not called if the email operation yields a thrown exception. You can use the [`processEmailError`](./The-Emails.PreAndPostProcessor-Interface#processemailerror) method to handle these errors instead.

- `void processPostEmail(Emails.Request request, Object results)`

**Note**: Depending on your use case, you may need to explicitly cast the results to the appropriate type based on the `operation` being processed:

| Email Operation                                                | Result Type                                                                                          |
| -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `RENDER_EMAIL_TEMPLATE`                                        | List&lt;[Emails.RenderEmailTemplateBodyResult](./The-Emails.RenderEmailTemplateBodyResult-Class)&gt; |
| `RENDER_STORED_EMAIL_TEMPLATE`                                 | `Messaging.SingleEmailMessage`                                                                       |
| `RESERVE_MASS_EMAIL_CAPACITY`, `RESERVE_SINGLE_EMAIL_CAPACITY` | `null`                                                                                               |
| `SEND_EMAIL`, `SEND_EMAIL_MESSAGE`                             | List&lt;[Emails.SendEmailResult](./The-Emails.SendEmailResult-Class)&gt;                             |
