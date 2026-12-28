This class records the emails and drafts that [`MockEmails`](./The-MockEmails-Class) sent. It contains methods that allow callers to inspect what was sent during the course of a test.

This type cannot be manually constructed. Read it from [`MockDatabase.Emails.SENT`](./The-MockDatabase-Class#emails), and clear it with `MockDatabase.Emails.eraseHistory()`.

Emails that `sendEmail` sent are recorded in order. Emails that failed, and emails from an `allOrNothing` send that threw, are not recorded. Drafts that `sendDraftEmail` processed are recorded by their `EmailMessage` Id, with their result, including failed ones. When [`MockDatabase.Emails.resetOnRollback`](./The-MockDatabase-Class#savepoints-and-rollbacks) is `true`, a rollback to a mock savepoint removes the emails and draft results recorded after it.

Like Salesforce, the history records each email's recipients when it sends. If a test changes an email and sends it again, `getSentTo` and `wasSentTo` find each send by the recipients it had. The history returns your `Messaging.Email` objects, though, not copies, since Apex can't clone them: an email changed after a send reads its new values.

---

### Methods

#### `getAll`

Returns every `Messaging.Email` that sent, in the order they sent. Drafts aren't included; use `getDraftResult` or `wasDraftSent` instead.

- `List<Messaging.Email> getAll()`

```apex
DatabaseLayer.useMocks();
DatabaseLayer.Emails.sendEmail(emailsToSend);
Assert.areEqual(emailsToSend, MockDatabase.Emails.SENT.getAll(), 'Did not send the emails');
```

#### `getDraftResult`

Returns the result of a draft's send, including a failed one. Returns `null` if the draft was never sent. Once a draft sends, a later failed send of it doesn't replace its result.

- `Emails.SendEmailResult getDraftResult(Id draftId)`

```apex
Emails.SendEmailResult result = MockDatabase.Emails.SENT.getDraftResult(draftId);
Assert.isFalse(result?.isSuccess(), 'Draft did not fail');
```

#### `getSentTo`

Returns the emails that sent to a recipient, in the order they sent.

- `List<Messaging.Email> getSentTo(String address)`: single emails with the address in their To, Cc, or Bcc addresses, ignoring case. Mass emails have no addresses, so they never match.
- `List<Messaging.Email> getSentTo(Id targetObjectId)`: single emails whose target object is the contact, lead, or user, and mass emails with it in their target objects. A single email set to `setTreatTargetObjectAsRecipient(false)` uses its target object only for merge fields, so it doesn't match.

```apex
List<Messaging.Email> sentToJane = MockDatabase.Emails.SENT.getSentTo('jdoe@example.com');
Assert.areEqual(1, sentToJane.size(), 'Wrong # of emails');
```

#### `wasDraftSent`

Determines if a draft sent. Returns `false` if the draft failed, or was never sent.

- `Boolean wasDraftSent(Id draftId)`

```apex
Assert.isTrue(MockDatabase.Emails.SENT.wasDraftSent(draftId), 'Did not send the draft');
```

#### `wasSentTo`

Determines if any email sent to a recipient. Matches recipients the same way as `getSentTo`.

- `Boolean wasSentTo(String address)`
- `Boolean wasSentTo(Id targetObjectId)`

```apex
Assert.isTrue(MockDatabase.Emails.SENT.wasSentTo('jdoe@example.com'), 'Did not email the address');
Assert.isTrue(MockDatabase.Emails.SENT.wasSentTo(contact.Id), 'Did not email the contact');
```
