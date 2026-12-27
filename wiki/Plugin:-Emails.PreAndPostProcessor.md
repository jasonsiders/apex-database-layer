This plugin allows developers to define logic to run immediately before, and/or immediately after an email operation runs. This can be used for specialized functions, like logging.

## Setup

First, create an apex class that will be used to define your logic. Requirements:

- Class must be `public`.
- Class must have a `public` 0-arg constructor (either explicit or implicit).
- Class must implement the [`Emails.PreAndPostProcessor`](./The-Emails.PreAndPostProcessor-Interface) interface.

```apex
public class SomeApexClass implements Emails.PreAndPostProcessor {
	// This sample PreAndPostProcessor logs email operations, using System.debug:
	public void processPreEmail(Emails.Request request) {
		System.debug('About to process ' + request?.operation + ': ' + JSON.serialize(request));
	}

	public void processPostEmail(Emails.Request request, Object results) {
		System.debug('Processed ' + request?.operation + ': ' + JSON.serialize(results));
	}

	public void processEmailError(Emails.Request request, Exception error) {
		System.debug(System.LoggingLevel.ERROR, request?.operation + ' error: ' + error);
	}
}
```

Next, go to `Setup > Custom Metadata Types > Database Layer Parameter > Manage Records` and create a new record with the following values:

| Field             | Value                                                               |
| ----------------- | ------------------------------------------------------------------- |
| **Label**         | Email Pre And Post Processor _(or any label you prefer)_            |
| **DeveloperName** | `EmailPreAndPostProcessor`                                          |
| **Value**         | The fully-qualified name of your Apex class (e.g., `SomeApexClass`) |

If your class also implements `Dml.PreAndPostProcessor` or `Soql.PreAndPostProcessor`, and the other parameters name it too, the framework loads one instance of it, and uses that instance for each parameter.

---

## What Does it Do?

Once set up, the framework will do the following:

- Call your class's [`processPreEmail`](./The-Emails.PreAndPostProcessor-Interface#processpreemail) method immediately _before_ processing an email operation
- Call your class's [`processPostEmail`](./The-Emails.PreAndPostProcessor-Interface#processpostemail) method immediately _after_ processing an email operation
- Call your class's [`processEmailError`](./The-Emails.PreAndPostProcessor-Interface#processemailerror) method if an exception is thrown during an email operation. After the interface method runs, the exception will be re-thrown.

The framework calls these methods for every [`Emails.Operation`](./The-Emails.Operation-Enum), with real or [mock](./Mocking-Emails) emails. `extractInboundEmail` isn't an operation, so it doesn't call them.

**Note:** If the email operation results in a thrown exception (ie., if a send fails and `allOrNothing=true`), then the `processPostEmail` method will _**not**_ be called.

**Note:** Without the _Draft Emails_ feature, `sendEmailMessage` throws a `System.UnexpectedException` that Apex can't catch, so `processEmailError` isn't called. See [`sendEmailMessage`](./The-Emails-Class#sendemailmessage).
