The `Emails` class sends, renders, and parses email.

It wraps the standard [`Messaging`](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_System_Messaging.htm) methods, so that tests can check what was sent, and simulate failures, without sending real email or depending on the org's email settings. See [Mocking Emails](./Mocking-Emails) for details.

The class is named `Emails` instead of `Messaging`, since a class named `Messaging` would hide the standard `System.Messaging` class.

## Constructing `Emails` Objects

`Emails` objects cannot be directly constructed via the `new` keyword. Instead, access the class and its methods via the `DatabaseLayer.Emails` static property:

```apex
Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
email.setToAddresses(new List<String>{ 'jdoe@example.com' });
email.setSubject('Your order has shipped');
email.setPlainTextBody('It will arrive on Tuesday.');
List<Messaging.Email> emailsToSend = new List<Messaging.Email>{ email };
List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emailsToSend);
```

The `DatabaseLayer` class is responsible for instantiating objects of the correct type at runtime. In `@IsTest` context, developers can call `DatabaseLayer.useMocks()`, and an instance of the [`MockEmails`](./The-MockEmails-Class) class will be returned instead:

```apex
DatabaseLayer.useMocks();
Assert.isInstanceOfType(DatabaseLayer.Emails, MockEmails.class, 'Not a mock');
```

## Methods

Each method mirrors the `Messaging` method of the same name. Methods that return `Messaging.SendEmailResult` or `Messaging.RenderEmailTemplateBodyResult` objects return [`Emails.SendEmailResult`](./The-Emails.SendEmailResult-Class) and [`Emails.RenderEmailTemplateBodyResult`](./The-Emails.RenderEmailTemplateBodyResult-Class) objects instead, since tests can't build the `Messaging` types.

Each method except `extractInboundEmail` runs as an [`Emails.Operation`](./The-Emails.Operation-Enum), and [plugins](./Plugin:-Emails.PreAndPostProcessor) run before and after it. Sends and renders also check the transaction's [limits](./The-DatabaseLayer.LimitException-Class) first.

### `extractInboundEmail`

Parses a raw email, in RFC 822 format, into a `Messaging.InboundEmail`. The source can be a `Blob`, or a `Messaging.InboundEmail.BinaryAttachment` whose `mimeTypeSubType` is `message/rfc822`, ex: an email forwarded as an attachment.

This method parses in memory and spends no limits, so it isn't an operation. Plugins don't run, and `MockEmails` calls the real `Messaging` method.

- `Messaging.InboundEmail extractInboundEmail(Messaging.InboundEmail.BinaryAttachment source, Boolean includeForwardedAttachments)`
- `Messaging.InboundEmail extractInboundEmail(Blob source, Boolean includeForwardedAttachments)`

```apex
Messaging.InboundEmail forwarded = DatabaseLayer.Emails.extractInboundEmail(attachment, false);
System.debug(forwarded?.subject);
```

### `renderEmailTemplate`

Replaces the merge fields in each body with the values of the `whoId` and `whatId` records. The single-body overload returns that body's result.

- `List<Emails.RenderEmailTemplateBodyResult> renderEmailTemplate(String whoId, String whatId, List<String> bodies)`
- `Emails.RenderEmailTemplateBodyResult renderEmailTemplate(String whoId, String whatId, String body)`

Each body spends one SOQL query, and a call takes at most 10 bodies. With 11 or more, the platform throws `System.EmailTemplateRenderException: LIMIT_EXCEEDED: Too many template bodies for request.`

An unknown merge field renders as empty text, and the body still succeeds. Malformed expressions, ex: `{!1/0}`, return an [`Emails.RenderEmailTemplateError`](./The-Emails.RenderEmailTemplateError-Class) instead.

```apex
List<String> bodies = new List<String>{ 'Hi {!Contact.FirstName}' };
List<Emails.RenderEmailTemplateBodyResult> results = DatabaseLayer.Emails.renderEmailTemplate(contactId, null, bodies);
String mergedBody = results?.get(0)?.getMergedBody();
```

### `renderStoredEmailTemplate`

Renders an email template into a `Messaging.SingleEmailMessage`, with the merge fields replaced by the values of the `whoId` and `whatId` records.

- `Messaging.SingleEmailMessage renderStoredEmailTemplate(String templateId, String whoId, String whatId)`
- `Messaging.SingleEmailMessage renderStoredEmailTemplate(String templateId, String whoId, String whatId, Messaging.AttachmentRetrievalOption attachmentRetrievalOption)`
- `Messaging.SingleEmailMessage renderStoredEmailTemplate(String templateId, String whoId, String whatId, Messaging.AttachmentRetrievalOption attachmentRetrievalOption, Boolean updateEmailTemplateUsage)`

Each call spends one SOQL query, even when it fails. When the template can't be rendered, ex: it doesn't exist, the platform throws a `System.EmailTemplateRenderException`.

```apex
Messaging.SingleEmailMessage email = DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, contactId, null);
```

### `reserveMassEmailCapacity`

Reserves capacity in the org's daily mass email limit, for the given number of addresses.

- `void reserveMassEmailCapacity(Integer amountReserved)`

See [Reserving Capacity](#reserving-capacity) for the exceptions it throws.

### `reserveSingleEmailCapacity`

Reserves capacity in the org's daily single email limit, for the given number of addresses.

- `void reserveSingleEmailCapacity(Integer amountReserved)`

See [Reserving Capacity](#reserving-capacity) for the exceptions it throws.

### `sendEmail`

Sends single and mass emails. Returns one result per email, in the same order as the emails. The single-email overloads return that email's result.

- `List<Emails.SendEmailResult> sendEmail(List<Messaging.Email> emails)`
- `List<Emails.SendEmailResult> sendEmail(List<Messaging.Email> emails, Boolean allOrNothing)`
- `Emails.SendEmailResult sendEmail(Messaging.Email email)`
- `Emails.SendEmailResult sendEmail(Messaging.Email email, Boolean allOrNothing)`

`allOrNothing` defaults to `true`. When `true`, one failed email throws a `System.EmailException`, and none of the emails send. When `false`, each failure comes back in its result:

```apex
List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emailsToSend, false);
for (Emails.SendEmailResult result : results) {
    if (!result.isSuccess()) {
        System.debug(result.getErrors());
    }
}
```

### `sendEmailMessage`

Sends draft `EmailMessage` records. Returns one result per draft, in the same order as the Ids. The single-draft overloads return that draft's result.

- `List<Emails.SendEmailResult> sendEmailMessage(List<Id> emailMessageIds)`
- `List<Emails.SendEmailResult> sendEmailMessage(List<Id> emailMessageIds, Boolean allOrNothing)`
- `Emails.SendEmailResult sendEmailMessage(Id emailMessageId)`
- `Emails.SendEmailResult sendEmailMessage(Id emailMessageId, Boolean allOrNothing)`

`allOrNothing` defaults to `true`. The Salesforce docs say that `Messaging.sendEmailMessage` ignores `allOrNothing`, but the platform honors it. When `true`, one failed draft throws a `System.EmailException`, ex: `SendEmailMessage failed. First exception on row N; first error: CODE, message: []`, and none of the drafts send. When `false`, each failure comes back in its result.

This method needs the _Draft Emails_ feature. To turn it on, enable Email-to-Case, Case Feed, and Draft Emails in Setup's Case settings. Without it, `Messaging.sendEmailMessage` throws `System.UnexpectedException: Draft Email not enabled.` for any input. This exception can't be caught: it escapes `catch (Exception)` blocks, `finally` blocks don't run, and plugins' [`processEmailError`](./The-Emails.PreAndPostProcessor-Interface#processemailerror) method doesn't see it. Apex can check for the feature before sending:

```apex
Map<String, SObjectField> fields = Schema.SObjectType.EmailMessage.fields.getMap();
Boolean isDraftEmailEnabled = fields?.containsKey('isprivatedraft');
if (isDraftEmailEnabled) {
    DatabaseLayer.Emails.sendEmailMessage(draftIds);
}
```

## Considerations

### Reserving Capacity

Past the org's daily limit, `reserveMassEmailCapacity` and `reserveSingleEmailCapacity` throw `System.HandledException: The daily limit for the org would be exceeded by this request`. When the org's email deliverability is _No access_ or _System email only_, they throw `System.NoAccessException: The organization is not permitted to send email`.

[`MockEmails`](./The-MockEmails-Class) can only throw the `System.HandledException`, since Apex can't throw a `System.NoAccessException` outside of Visualforce and Aura. Code that handles both the same way should catch `Exception`, so that tests cover the same path:

```apex
try {
    DatabaseLayer.Emails.reserveSingleEmailCapacity(contacts.size());
} catch (Exception error) {
    // Defer the emails to a later job
}
```

### Limits

- Only `sendEmail` and `sendEmailMessage` spend email invocations, which are limited to 10 per transaction. A call to either with an empty list still spends one.
- `renderEmailTemplate` spends one SOQL query per body, and `renderStoredEmailTemplate` spends one.
- `sendEmailMessage` takes at most 10 drafts per call. With 11 or more, `Messaging.sendEmailMessage` throws an uncatchable `System.LimitException: Too many emails for request.`, so the framework throws a `DatabaseLayer.LimitException` with the same message first.
- Before each of these calls, the framework checks the limit, and throws a [`DatabaseLayer.LimitException`](./The-DatabaseLayer.LimitException-Class) if the call would exceed it.

### Failed Sends

When the org's email deliverability is off, sends fail with `NO_SINGLE_MAIL_PERMISSION` (_Single email is not enabled for your organization or profile._). Past the org's daily limits, they fail with `SINGLE_EMAIL_LIMIT_EXCEEDED` or `MASS_MAIL_LIMIT_EXCEEDED`. See [Mocking Emails](./Mocking-Emails#simulating-failures) to simulate these in tests.

### Variables Named `emails`

Apex ignores case, so in a scope with a variable named `emails`, the name `Emails` in an expression refers to the variable instead of the class. For example, `Emails.Operation.SEND_EMAIL` fails to compile, with `Variable does not exist: Operation`. Type names, ex: `List<Emails.SendEmailResult>`, still compile. Name these variables something else, ex: `emailsToSend`.
