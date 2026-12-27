Represents the parameters that the framework uses to process each email operation. All requests include the operation being processed, and the parameters of the method that was called.

This type cannot be manually constructed, and all of its properties are read-only. The framework auto-generates an `Emails.Request` object whenever you call a `DatabaseLayer.Emails` method, except `extractInboundEmail`. [Plugins](./The-Emails.PreAndPostProcessor-Interface) and the [`MockEmails.Attempt`](./The-MockEmails.Attempt-Class) class receive it.

### Properties:

All properties are read-only. Each operation only sets the properties of the method that was called; the rest are `null`:

| Property Name             | Data Type                                                | Details                                                                                                                                                         |
| ------------------------- | -------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| allOrNothing              | Boolean                                                  | Whether one failure fails, and sends, none of the emails. Only present in `SEND_EMAIL` and `SEND_EMAIL_MESSAGE` operations. `true` when the caller left it out. |
| amountReserved            | Integer                                                  | The number of addresses to reserve capacity for. Only present in `RESERVE_MASS_EMAIL_CAPACITY` and `RESERVE_SINGLE_EMAIL_CAPACITY` operations.                  |
| attachmentRetrievalOption | Messaging.AttachmentRetrievalOption                      | Whether to include the template's attachments. Only present in a `RENDER_STORED_EMAIL_TEMPLATE` operation, when the caller passed it.                           |
| bodies                    | List&lt;String&gt;                                       | The texts to merge. Only present in a `RENDER_EMAIL_TEMPLATE` operation.                                                                                        |
| emailMessageIds           | List&lt;Id&gt;                                           | The draft `EmailMessage` records to send. Only present in a `SEND_EMAIL_MESSAGE` operation.                                                                     |
| emails                    | List&lt;[Emails.Message](./The-Emails.Message-Class)&gt; | The single and mass emails to send, each wrapped in a summary. Only present in a `SEND_EMAIL` operation.                                                        |
| operation                 | [Emails.Operation](./The-Emails.Operation-Enum)          | The type of email operation being processed. This is always present.                                                                                            |
| templateId                | String                                                   | The email template to render. Only present in a `RENDER_STORED_EMAIL_TEMPLATE` operation.                                                                       |
| updateEmailTemplateUsage  | Boolean                                                  | Whether a successful render updates the template's usage. Only present in a `RENDER_STORED_EMAIL_TEMPLATE` operation, when the caller passed it.                |
| whatId                    | String                                                   | The record whose merge fields to use, ex: an account. Only present in `RENDER_EMAIL_TEMPLATE` and `RENDER_STORED_EMAIL_TEMPLATE` operations.                    |
| whoId                     | String                                                   | The contact, lead, or user whose merge fields to use. Only present in `RENDER_EMAIL_TEMPLATE` and `RENDER_STORED_EMAIL_TEMPLATE` operations.                    |

### JSON-Serialization

For logging purposes, you can JSON-serialize the `Emails.Request`. The [built-in loggers](./The-Plugin-Framework#built-in-loggers) write the serialized request into each entry's message.

A `SEND_EMAIL` request includes each email's [`Emails.Message`](./The-Emails.Message-Class) summary, but not its bodies or attachments, since the wrapped emails are `transient`.
