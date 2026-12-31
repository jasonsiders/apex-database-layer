Evaluates a given [`MockEmails.Attempt`](./The-MockEmails.Attempt-Class), and returns a `Messaging.SendEmailError` if the attempt should fail.

Register an implementation with [`MockDatabase.Emails.shouldFailIf`](./The-MockDatabase-Class#emails).

---

### Methods

#### `checkFailure`

- `Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt)`

The only required method to be implemented by the interface. This method is called once per [attempt](./The-MockEmails.Attempt-Class): once per email or draft in a send, and once per call for reserves and renders.

If `null` is returned, the attempt will succeed. If an error is returned, the attempt will fail. Build the error with [`MockEmails.initError`](./The-MockEmails-Class#initerror), since `Messaging.SendEmailError` has no public constructor.

Failures in `MockDatabase.Emails.FAILURES` are checked in order, and the first error returned fails the attempt. The error's effect depends on the operation:

| Operation                                                      | Effect of an error                                                                                                                                                          |
| -------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `SEND_EMAIL`, `SEND_DRAFT_EMAIL`                               | If `allOrNothing == true`, throws a `System.EmailException` with the error's code and message, and nothing sends. Else, the email's or draft's result fails with the error. |
| `RENDER_EMAIL_TEMPLATE`                                        | Every body's result fails, with an error that copies the error's code and message.                                                                                          |
| `RENDER_STORED_EMAIL_TEMPLATE`                                 | Throws a `System.EmailTemplateRenderException` with the error's code and message, ex: `UNKNOWN_EXCEPTION: Failed by MockEmails.shouldFail()`.                               |
| `RESERVE_MASS_EMAIL_CAPACITY`, `RESERVE_SINGLE_EMAIL_CAPACITY` | Throws `System.HandledException: The daily limit for the org would be exceeded by this request`, whatever the error.                                                        |

Example:

```apex
public class FailAddress implements MockEmails.ConditionalFailure {
	private String address;

	public FailAddress(String address) {
		this.address = address;
	}

	public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
		// Fail any single email sent to the address
		Boolean isSingleEmail = attempt?.email instanceof Messaging.SingleEmailMessage;
		Messaging.SingleEmailMessage email = isSingleEmail ? (Messaging.SingleEmailMessage) attempt.email : null;
		if (email?.getToAddresses()?.contains(this.address) == true) {
			return MockEmails.initError(System.StatusCode.INVALID_EMAIL_ADDRESS, 'Invalid address: ' + this.address);
		} else {
			// Success!
			return null;
		}
	}
}
```
