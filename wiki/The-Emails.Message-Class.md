Represents one email in a send, in an [`Emails.Request`](./The-Emails.Request-Class). The built-in loggers also log a rendered email from `renderStoredEmailTemplate` as its summary.

This class wraps a `Messaging.Email`, single or mass, and summarizes it. The wrapped email is `transient`, so a JSON-serialized request, ex: in a [built-in logger](./The-Plugin-Framework#built-in-loggers)'s entry, includes each email's summary, but not its bodies or attachments.

## Properties

Each property is read-only.

| Property Name   | Data Type          | Details                                                                                                                       |
| --------------- | ------------------ | ----------------------------------------------------------------------------------------------------------------------------- |
| abbreviatedBody | String             | The first 255 characters of the plain text body, or of the HTML body if there is no plain text body. `null` for a mass email. |
| bccAddresses    | List&lt;String&gt; | The Bcc addresses. `null` for a mass email.                                                                                   |
| ccAddresses     | List&lt;String&gt; | The Cc addresses. `null` for a mass email.                                                                                    |
| numAttachments  | Integer            | The number of file and entity attachments. `null` for a mass email.                                                           |
| subject         | String             | The subject. `null` for a mass email.                                                                                         |
| targetObjectIds | List&lt;Id&gt;     | A single email's target object, or a mass email's target objects. `null` if there are none.                                   |
| templateId      | Id                 | The email template.                                                                                                           |
| toAddresses     | List&lt;String&gt; | The To addresses. `null` for a mass email.                                                                                    |
| whatId          | Id                 | The record whose merge fields the email uses. `null` for a mass email.                                                        |

## Constructors

### `Emails.Message(Messaging.Email email)`

Wraps a single or mass email, ex: so a plugin can log a rendered email without its bodies or attachments.

```apex
Emails.Message message = new Emails.Message(email);
System.debug(JSON.serialize(message));
```

## Methods

### `toMessagingType`

Returns the wrapped `Messaging.Email`, ex: for a plugin that reads its bodies or attachments. Since the email is `transient`, a deserialized message returns `null`.

- `Messaging.Email toMessagingType()`

```apex
public void processPreEmail(Emails.Request request) {
    for (Emails.Message message : request?.emails ?? new List<Emails.Message>{}) {
        Messaging.Email email = message?.toMessagingType();
        if (email instanceof Messaging.SingleEmailMessage) {
            Messaging.SingleEmailMessage singleEmail = (Messaging.SingleEmailMessage) email;
            System.debug(singleEmail.getPlainTextBody());
        }
    }
}
```
