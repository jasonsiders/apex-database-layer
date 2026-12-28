/** @description Tests MockEmails, which records email operations instead of running them */
@IsTest
private class MockEmailsTest {
	/** @description The message each test failure returns */
	private static final String FAILURE_MESSAGE = 'Testing';

	static {
		DatabaseLayer.useMocks();
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldRecordSentEmailsWithoutSendingThem() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };

		Test.startTest();
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emails);
		// Read before stopTest, which restores the limits counted before startTest
		Integer invocations = Limits.getEmailInvocations();
		Test.stopTest();

		Assert.areEqual(1, results?.size(), 'Wrong # of results');
		Assert.isTrue(results?.get(0)?.isSuccess(), 'Did not succeed');
		Assert.isTrue(results?.get(0)?.getErrors()?.isEmpty(), 'Wrong errors');
		Assert.isNull(results?.get(0)?.toMessagingType(), 'A mock result has no native result');
		Assert.areEqual(emails, MockEmails.SENT.getAll(), 'Did not record the email');
		Assert.areEqual(0, invocations, 'Sent a real email');
	}

	@IsTest
	private static void shouldFindEmailsByAddress() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		email.setBccAddresses(new List<String>{ 'jsmith@example.com.invalid' });
		email.setCcAddresses(new List<String>{ 'jjones@example.com.invalid' });
		Messaging.SingleEmailMessage otherEmail = DatabaseLayerTestUtils.initEmail('other@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email, otherEmail };

		Test.startTest();
		DatabaseLayer.Emails.sendEmail(emails);
		Test.stopTest();

		List<Messaging.Email> expected = new List<Messaging.Email>{ email };
		List<Messaging.Email> toMatches = MockEmails.SENT.getSentTo('JDOE@example.com.invalid');
		Assert.areEqual(expected, toMatches, 'Wrong To match');
		List<Messaging.Email> ccMatches = MockEmails.SENT.getSentTo('jjones@example.com.invalid');
		Assert.areEqual(expected, ccMatches, 'Wrong Cc match');
		List<Messaging.Email> bccMatches = MockEmails.SENT.getSentTo('jsmith@example.com.invalid');
		Assert.areEqual(expected, bccMatches, 'Wrong Bcc match');
		Boolean sentToAddress = MockEmails.SENT.wasSentTo('jdoe@example.com.invalid');
		Assert.isTrue(sentToAddress, 'Did not find the address');
		Boolean sentToUnusedAddress = MockEmails.SENT.wasSentTo('nobody@example.com.invalid');
		Assert.isFalse(sentToUnusedAddress, 'Found an unused address');
	}

	@IsTest
	private static void shouldFindEmailsByTargetObject() {
		Id contactId = MockRecord.initRecordId(Contact.SObjectType);
		Id leadId = MockRecord.initRecordId(Lead.SObjectType);
		Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
		email.setTargetObjectId(contactId);
		Messaging.MassEmailMessage massEmail = new Messaging.MassEmailMessage();
		massEmail.setTargetObjectIds(new List<Id>{ contactId, leadId });
		List<Messaging.Email> emails = new List<Messaging.Email>{ email, massEmail };

		Test.startTest();
		DatabaseLayer.Emails.sendEmail(emails);
		Test.stopTest();

		List<Messaging.Email> contactMatches = MockEmails.SENT.getSentTo(contactId);
		Assert.areEqual(emails, contactMatches, 'Wrong contact matches');
		List<Messaging.Email> expected = new List<Messaging.Email>{ massEmail };
		List<Messaging.Email> leadMatches = MockEmails.SENT.getSentTo(leadId);
		Assert.areEqual(expected, leadMatches, 'Wrong lead matches');
		Boolean sentToLead = MockEmails.SENT.wasSentTo(leadId);
		Assert.isTrue(sentToLead, 'Did not find the lead');
		Id userId = UserInfo.getUserId();
		Boolean sentToUser = MockEmails.SENT.wasSentTo(userId);
		Assert.isFalse(sentToUser, 'Found an unused target');
	}

	@IsTest
	private static void shouldNotFindATargetObjectUsedOnlyForMergeFields() {
		Id contactId = MockRecord.initRecordId(Contact.SObjectType);
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		email.setTargetObjectId(contactId);
		email.setTreatTargetObjectAsRecipient(false);
		List<Messaging.Email> emailsToSend = new List<Messaging.Email>{ email };
		Id missingId = null;

		Test.startTest();
		DatabaseLayer.Emails.sendEmail(emailsToSend);
		Test.stopTest();

		Boolean sentToContact = MockEmails.SENT.wasSentTo(contactId);
		Assert.isFalse(sentToContact, 'Found a target object used only for merge fields');
		Boolean sentToMissingId = MockEmails.SENT.wasSentTo(missingId);
		Assert.isFalse(sentToMissingId, 'Found a null target object');
	}

	@IsTest
	private static void shouldFindAReusedEmailByTheRecipientsOfEachSend() {
		Id firstContactId = MockRecord.initRecordId(Contact.SObjectType);
		Id secondContactId = MockRecord.initRecordId(Contact.SObjectType);
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('alice@example.com.invalid');
		email.setTargetObjectId(firstContactId);
		List<Messaging.Email> emailsToSend = new List<Messaging.Email>{ email };
		DatabaseLayer.Emails.sendEmail(emailsToSend);
		email.setToAddresses(new List<String>{ 'bob@example.com.invalid' });
		email.setTargetObjectId(secondContactId);

		Test.startTest();
		DatabaseLayer.Emails.sendEmail(emailsToSend);
		Test.stopTest();

		Boolean sentToAlice = MockEmails.SENT.wasSentTo('alice@example.com.invalid');
		Assert.isTrue(sentToAlice, 'Lost the first send\'s address');
		Boolean sentToFirstContact = MockEmails.SENT.wasSentTo(firstContactId);
		Assert.isTrue(sentToFirstContact, 'Lost the first send\'s target object');
		List<Messaging.Email> sentToBob = MockEmails.SENT.getSentTo('bob@example.com.invalid');
		Assert.areEqual(1, sentToBob?.size(), 'Wrong # of emails sent to the second address');
		List<Messaging.Email> sentToSecondContact = MockEmails.SENT.getSentTo(secondContactId);
		Assert.areEqual(1, sentToSecondContact?.size(), 'Wrong # of emails sent to the second target object');
	}

	@IsTest
	private static void shouldFailEverySendAfterShouldFail() {
		MockEmails.shouldFail();
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };

		Test.startTest();
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emails, false);
		Test.stopTest();

		Assert.isFalse(results?.get(0)?.isSuccess(), 'Did not fail');
		Assert.areEqual(1, results?.get(0)?.getErrors()?.size(), 'Wrong # of errors');
		Assert.isTrue(MockEmails.SENT.getAll()?.isEmpty(), 'Recorded a failed email');
	}

	@IsTest
	private static void shouldSucceedAfterShouldSucceed() {
		MockEmails.shouldFail();
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };

		Test.startTest();
		MockEmails.shouldSucceed();
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emails);
		Test.stopTest();

		Assert.isTrue(results?.get(0)?.isSuccess(), 'Did not succeed');
	}

	@IsTest
	private static void shouldFailOnlyTheEmailsAFailureMatches() {
		MockEmails.ConditionalFailure failure = new MockEmailsTest.AddressFailure('fail@example.com.invalid');
		MockEmails.shouldFailIf(failure);
		Messaging.SingleEmailMessage passing = DatabaseLayerTestUtils.initEmail('pass@example.com.invalid');
		Messaging.SingleEmailMessage failing = DatabaseLayerTestUtils.initEmail('fail@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ passing, failing };

		Test.startTest();
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emails, false);
		Test.stopTest();

		Assert.isTrue(results?.get(0)?.isSuccess(), 'Failed the wrong email');
		Assert.isFalse(results?.get(1)?.isSuccess(), 'Did not fail the matching email');
		Messaging.SendEmailError error = results?.get(1)?.getErrors()?.get(0);
		Assert.areEqual(System.StatusCode.SINGLE_EMAIL_LIMIT_EXCEEDED, error?.getStatusCode(), 'Wrong status code');
		Assert.areEqual(MockEmailsTest.FAILURE_MESSAGE, error?.getMessage(), 'Wrong message');
		List<Messaging.Email> expected = new List<Messaging.Email>{ passing };
		Assert.areEqual(expected, MockEmails.SENT.getAll(), 'Recorded the failed email');
	}

	@IsTest
	private static void shouldThrowWhenAnAllOrNothingSendFails() {
		MockEmails.ConditionalFailure failure = new MockEmailsTest.AddressFailure('fail@example.com.invalid');
		MockEmails.shouldFailIf(failure);
		Messaging.SingleEmailMessage passing = DatabaseLayerTestUtils.initEmail('pass@example.com.invalid');
		Messaging.SingleEmailMessage failing = DatabaseLayerTestUtils.initEmail('fail@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ passing, failing };
		String expected =
			'SendEmail failed. First exception on row 1; first error: SINGLE_EMAIL_LIMIT_EXCEEDED, ' +
			MockEmailsTest.FAILURE_MESSAGE +
			': []';
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendEmail(emails);
			Assert.fail('Did not throw a System.EmailException');
		} catch (System.EmailException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
		Assert.isTrue(MockEmails.SENT.getAll()?.isEmpty(), 'Recorded an email from a failed send');
	}

	@IsTest
	private static void shouldThrowOnANullListOfEmails() {
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendEmail((List<Messaging.Email>) null);
			Assert.fail('Did not throw a System.IllegalArgumentException');
		} catch (System.IllegalArgumentException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual('null is not a valid list.', caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldCheckTheEmailInvocationLimit() {
		MockDatabase.Limits.simulate();
		MockDatabase.Limits.setUsage(DatabaseLayer.GovernorLimit.EMAIL_INVOCATIONS, Limits.getLimitEmailInvocations());
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendEmail(emails);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();

		Assert.isTrue(MockEmails.SENT.getAll()?.isEmpty(), 'Recorded an email past the limit');
	}

	@IsTest
	private static void shouldEraseHistory() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
		List<Id> draftIds = new List<Id>{ draftId };
		DatabaseLayer.Emails.sendEmail(emails);
		DatabaseLayer.Emails.sendDraftEmail(draftIds);

		Test.startTest();
		MockEmails.eraseHistory();
		Test.stopTest();

		Assert.isTrue(MockEmails.SENT.getAll()?.isEmpty(), 'Did not erase emails');
		Emails.SendEmailResult draftResult = MockEmails.SENT.getDraftResult(draftId);
		Assert.isNull(draftResult, 'Did not erase drafts');
	}

	@IsTest
	private static void shouldRecordEachDraftResult() {
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
		List<Id> draftIds = new List<Id>{ draftId };

		Test.startTest();
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendDraftEmail(draftIds);
		Test.stopTest();

		Assert.areEqual(1, results?.size(), 'Wrong # of results');
		Assert.isTrue(results?.get(0)?.isSuccess(), 'Did not succeed');
		Emails.SendEmailResult draftResult = MockEmails.SENT.getDraftResult(draftId);
		Assert.areEqual(results?.get(0), draftResult, 'Wrong result');
		Boolean draftSent = MockEmails.SENT.wasDraftSent(draftId);
		Assert.isTrue(draftSent, 'Did not send the draft');
		Assert.isTrue(MockEmails.SENT.getAll()?.isEmpty(), 'Recorded a draft as a Messaging.Email');
	}

	@IsTest
	private static void shouldSendOneDraft() {
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);

		Test.startTest();
		Emails.SendEmailResult result = DatabaseLayer.Emails.sendDraftEmail(draftId);
		Test.stopTest();

		Assert.isTrue(result?.isSuccess(), 'Did not succeed');
		Boolean draftSent = MockEmails.SENT.wasDraftSent(draftId);
		Assert.isTrue(draftSent, 'Did not send the draft');
	}

	@IsTest
	private static void shouldReturnTheFailureOfOneDraftWhenNotAllOrNothing() {
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
		MockEmails.shouldFail();

		Test.startTest();
		Emails.SendEmailResult result = DatabaseLayer.Emails.sendDraftEmail(draftId, false);
		Test.stopTest();

		Assert.isFalse(result?.isSuccess(), 'Did not fail');
		Boolean draftSent = MockEmails.SENT.wasDraftSent(draftId);
		Assert.isFalse(draftSent, 'Sent the failing draft');
	}

	@IsTest
	private static void shouldSendTenDraftsInOneCall() {
		List<Id> draftIds = new List<Id>{};
		for (Integer index = 0; index < 10; index++) {
			Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
			draftIds?.add(draftId);
		}

		Test.startTest();
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendDraftEmail(draftIds);
		Test.stopTest();

		Assert.areEqual(10, results?.size(), 'Wrong # of results');
	}

	@IsTest
	private static void shouldKeepADraftsSuccessAfterAFailedRetry() {
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
		List<Id> draftIds = new List<Id>{ draftId };
		DatabaseLayer.Emails.sendDraftEmail(draftIds);
		MockEmails.shouldFail();

		Test.startTest();
		DatabaseLayer.Emails.sendDraftEmail(draftIds, false);
		Test.stopTest();

		Boolean draftSent = MockEmails.SENT.wasDraftSent(draftId);
		Assert.isTrue(draftSent, 'Forgot that the draft sent');
		Emails.SendEmailResult result = MockEmails.SENT.getDraftResult(draftId);
		Assert.isTrue(result?.isSuccess(), 'Replaced the successful result');
	}

	@IsTest
	private static void shouldRecordFailedDraftResults() {
		Id passingId = MockRecord.initRecordId(EmailMessage.SObjectType);
		Id failingId = MockRecord.initRecordId(EmailMessage.SObjectType);
		MockEmails.ConditionalFailure failure = new MockEmailsTest.DraftFailure(failingId);
		MockEmails.shouldFailIf(failure);
		List<Id> draftIds = new List<Id>{ passingId, failingId };

		Test.startTest();
		DatabaseLayer.Emails.sendDraftEmail(draftIds, false);
		Test.stopTest();

		Boolean passingSent = MockEmails.SENT.wasDraftSent(passingId);
		Assert.isTrue(passingSent, 'Did not send the passing draft');
		Boolean failingSent = MockEmails.SENT.wasDraftSent(failingId);
		Assert.isFalse(failingSent, 'Sent the failing draft');
		Emails.SendEmailResult failedResult = MockEmails.SENT.getDraftResult(failingId);
		Assert.isFalse(failedResult?.isSuccess(), 'Did not record the failed result');
	}

	@IsTest
	private static void shouldThrowWhenAnAllOrNothingDraftSendFails() {
		Id passingId = MockRecord.initRecordId(EmailMessage.SObjectType);
		Id failingId = MockRecord.initRecordId(EmailMessage.SObjectType);
		MockEmails.ConditionalFailure failure = new MockEmailsTest.DraftFailure(failingId);
		MockEmails.shouldFailIf(failure);
		List<Id> draftIds = new List<Id>{ passingId, failingId };
		String expected =
			'SendEmailMessage failed. First exception on row 1; first error: SINGLE_EMAIL_LIMIT_EXCEEDED, ' +
			MockEmailsTest.FAILURE_MESSAGE +
			': []';
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendDraftEmail(draftIds);
			Assert.fail('Did not throw a System.EmailException');
		} catch (System.EmailException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
		Emails.SendEmailResult passingResult = MockEmails.SENT.getDraftResult(passingId);
		Assert.isNull(passingResult, 'Recorded a draft from a failed send');
	}

	@IsTest
	private static void shouldThrowOnANullListOfDrafts() {
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendDraftEmail((List<Id>) null);
			Assert.fail('Did not throw a System.IllegalArgumentException');
		} catch (System.IllegalArgumentException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual('null is not a valid list.', caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldReserveCapacityByDefault() {
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.reserveMassEmailCapacity(1000000);
			DatabaseLayer.Emails.reserveSingleEmailCapacity(1000000);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Did not reserve capacity');
	}

	@IsTest
	private static void shouldFailOnlyTheReserveAFailureMatches() {
		MockEmails.ConditionalFailure failure = new MockEmailsTest.OperationFailure(
			Emails.Operation.RESERVE_MASS_EMAIL_CAPACITY
		);
		MockEmails.shouldFailIf(failure);
		Exception caught;

		Test.startTest();
		DatabaseLayer.Emails.reserveSingleEmailCapacity(1);
		try {
			DatabaseLayer.Emails.reserveMassEmailCapacity(1);
			Assert.fail('Did not throw a System.HandledException');
		} catch (System.HandledException error) {
			caught = error;
		}
		Test.stopTest();

		String expected = 'The daily limit for the org would be exceeded by this request';
		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldEchoEachBodyByDefault() {
		List<String> bodies = new List<String>{ 'Hi {!Contact.FirstName}', 'Testing' };

		Test.startTest();
		List<Emails.RenderEmailTemplateBodyResult> results = DatabaseLayer.Emails.renderEmailTemplate(
			null,
			null,
			bodies
		);
		Test.stopTest();

		Assert.areEqual(2, results?.size(), 'Wrong # of results');
		for (Integer index = 0; index < bodies?.size(); index++) {
			Emails.RenderEmailTemplateBodyResult result = results?.get(index);
			Assert.isTrue(result?.getSuccess(), 'Did not succeed');
			Assert.areEqual(bodies?.get(index), result?.getMergedBody(), 'Wrong merged body');
			Assert.isNull(result?.getErrors(), 'Wrong errors');
		}
	}

	@IsTest
	private static void shouldFailEveryBodyWhenARenderFails() {
		MockEmails.ConditionalFailure failure = new MockEmailsTest.OperationFailure(
			Emails.Operation.RENDER_EMAIL_TEMPLATE
		);
		MockEmails.shouldFailIf(failure);
		List<String> bodies = new List<String>{ 'Hi {!Contact.FirstName}', 'Testing' };

		Test.startTest();
		List<Emails.RenderEmailTemplateBodyResult> results = DatabaseLayer.Emails.renderEmailTemplate(
			null,
			null,
			bodies
		);
		Test.stopTest();

		for (Emails.RenderEmailTemplateBodyResult result : results) {
			Assert.isFalse(result?.getSuccess(), 'Did not fail');
			Assert.isNull(result?.getMergedBody(), 'Merged a failed body');
			Emails.RenderEmailTemplateError error = result?.getErrors()?.get(0);
			Assert.areEqual(System.StatusCode.SINGLE_EMAIL_LIMIT_EXCEEDED, error?.getStatusCode(), 'Wrong code');
			Assert.areEqual(MockEmailsTest.FAILURE_MESSAGE, error?.getMessage(), 'Wrong message');
			Assert.isNull(error?.toMessagingType(), 'A mock error has no native error');
		}
	}

	@IsTest
	private static void shouldThrowWhenARenderHasTooManyBodies() {
		List<String> bodies = new List<String>{};
		for (Integer index = 0; index < 11; index++) {
			bodies.add('Testing');
		}
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderEmailTemplate(null, null, bodies);
			Assert.fail('Did not throw a System.EmailTemplateRenderException');
		} catch (System.EmailTemplateRenderException error) {
			caught = error;
		}
		Test.stopTest();

		String expected = 'LIMIT_EXCEEDED: Too many template bodies for request.';
		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldThrowWhenAStoredTemplateIdIsNotATemplate() {
		Id templateId = MockRecord.initRecordId(Account.SObjectType);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, null, null);
			Assert.fail('Did not throw a System.EmailTemplateRenderException');
		} catch (System.EmailTemplateRenderException error) {
			caught = error;
		}
		Test.stopTest();

		String expected = 'INVALID_ID_FIELD: The supplied templateId is not a valid EmailTemplate ID: ' + templateId;
		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldThrowWhenAMergeRecordIdIsInvalid() {
		Id templateId = MockRecord.initRecordId(EmailTemplate.SObjectType);
		Id whoId = MockRecord.initRecordId(Contact.SObjectType);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, whoId, 'abc');
			Assert.fail('Did not throw a System.EmailTemplateRenderException');
		} catch (System.EmailTemplateRenderException error) {
			caught = error;
		}
		Test.stopTest();

		String expected = 'INVALID_ID_FIELD: The supplied whatId is not a valid ID: abc';
		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldRunPluginsAroundASend() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initEmailPlugin(pluginName);
		Messaging.EmailFileAttachment attachment = new Messaging.EmailFileAttachment();
		Blob body = Blob.valueOf('Testing');
		attachment.setBody(body);
		attachment.setFileName('testing.txt');
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		email.setFileAttachments(new List<Messaging.EmailFileAttachment>{ attachment });
		List<Messaging.Email> emailsToSend = new List<Messaging.Email>{ email };

		Test.startTest();
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emailsToSend);
		Test.stopTest();

		Assert.isTrue(results?.get(0)?.isSuccess(), 'Did not succeed');
		DatabaseLayerTestUtils.EmailPluginSpy.assertCalls(1, 0, 1);
	}

	@IsTest
	private static void shouldRenderAStoredTemplateWithItsIds() {
		Id templateId = MockRecord.initRecordId(EmailTemplate.SObjectType);
		Id whoId = MockRecord.initRecordId(Contact.SObjectType);
		Id whatId = MockRecord.initRecordId(Account.SObjectType);

		Test.startTest();
		Messaging.SingleEmailMessage result = DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, whoId, whatId);
		Test.stopTest();

		Assert.areEqual(templateId, result?.getTemplateId(), 'Wrong template');
		Assert.areEqual(whoId, result?.getTargetObjectId(), 'Wrong target object');
		Assert.areEqual(whatId, result?.getWhatId(), 'Wrong what');
	}

	@IsTest
	private static void shouldThrowWhenAStoredRenderFails() {
		MockEmails.shouldFail();
		Id templateId = MockRecord.initRecordId(EmailTemplate.SObjectType);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, null, null);
			Assert.fail('Did not throw a System.EmailTemplateRenderException');
		} catch (System.EmailTemplateRenderException error) {
			caught = error;
		}
		Test.stopTest();

		Boolean isFailureMessage = caught?.getMessage()?.startsWith('UNKNOWN_EXCEPTION: ');
		Assert.isTrue(isFailureMessage, 'Wrong message: ' + caught);
	}

	@IsTest
	private static void shouldPassEachAttemptToTheFailures() {
		MockEmailsTest.AttemptRecorder recorder = new MockEmailsTest.AttemptRecorder();
		MockEmails.shouldFailIf(recorder);
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emailsToSend = new List<Messaging.Email>{ email };
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
		List<Id> draftIds = new List<Id>{ draftId };

		Test.startTest();
		DatabaseLayer.Emails.sendEmail(emailsToSend);
		DatabaseLayer.Emails.sendDraftEmail(draftIds);
		DatabaseLayer.Emails.reserveSingleEmailCapacity(1);
		Test.stopTest();

		Assert.areEqual(3, recorder.attempts?.size(), 'Wrong # of attempts');
		MockEmails.Attempt sendAttempt = recorder.attempts?.get(0);
		Assert.areEqual(Emails.Operation.SEND_EMAIL, sendAttempt?.request?.operation, 'Wrong send operation');
		Assert.areEqual(email, sendAttempt?.email, 'Wrong email');
		Emails.Message message = sendAttempt?.request?.emails?.get(0);
		Assert.areEqual(email, message?.toMessagingType(), 'Did not wrap the email in the request');
		Assert.isNull(sendAttempt?.draftId, 'Set a draft on an email');
		MockEmails.Attempt draftAttempt = recorder.attempts?.get(1);
		Assert.areEqual(draftId, draftAttempt?.draftId, 'Wrong draft');
		Assert.isNull(draftAttempt?.email, 'Set an email on a draft');
		MockEmails.Attempt reserveAttempt = recorder.attempts?.get(2);
		Assert.areEqual(1, reserveAttempt?.request?.amountReserved, 'Wrong amount reserved');
	}

	@IsTest
	private static void shouldInitAnError() {
		Test.startTest();
		Messaging.SendEmailError error = MockEmails.initError(System.StatusCode.NO_MASS_MAIL_PERMISSION, 'Testing');
		Test.stopTest();

		Assert.areEqual(System.StatusCode.NO_MASS_MAIL_PERMISSION, error?.getStatusCode(), 'Wrong status code');
		Assert.areEqual('Testing', error?.getMessage(), 'Wrong message');
		Assert.isTrue(error?.getFields()?.isEmpty(), 'Wrong fields');
	}

	// **** HELPER **** //

	/**
	 * @description Builds the error each test failure returns
	 * @return The error
	 */
	private static Messaging.SendEmailError initFailure() {
		return MockEmails.initError(System.StatusCode.SINGLE_EMAIL_LIMIT_EXCEEDED, MockEmailsTest.FAILURE_MESSAGE);
	}

	/** @description Fails each email sent to an address */
	private class AddressFailure implements MockEmails.ConditionalFailure {
		/** @description The address to fail */
		private String address;

		/**
		 * @description Fails each email sent to the address
		 * @param address The address to fail
		 */
		private AddressFailure(String address) {
			this.address = address;
		}

		/**
		 * @description Fails the attempt if it sends an email to the address
		 * @param attempt The attempt
		 * @return The error, or null
		 */
		public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
			Messaging.SingleEmailMessage email = (Messaging.SingleEmailMessage) attempt?.email;
			Boolean isMatch = email?.getToAddresses()?.contains(this.address) == true;
			return isMatch ? MockEmailsTest.initFailure() : null;
		}
	}

	/** @description Records each attempt, and fails none */
	private class AttemptRecorder implements MockEmails.ConditionalFailure {
		/** @description Each attempt, in order */
		private final List<MockEmails.Attempt> attempts = new List<MockEmails.Attempt>{};

		/**
		 * @description Records the attempt
		 * @param attempt The attempt
		 * @return Null, so the attempt succeeds
		 */
		public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
			this.attempts?.add(attempt);
			return null;
		}
	}

	/** @description Fails one draft */
	private class DraftFailure implements MockEmails.ConditionalFailure {
		/** @description The draft to fail */
		private Id draftId;

		/**
		 * @description Fails one draft
		 * @param draftId The draft to fail
		 */
		private DraftFailure(Id draftId) {
			this.draftId = draftId;
		}

		/**
		 * @description Fails the attempt if it sends the draft
		 * @param attempt The attempt
		 * @return The error, or null
		 */
		public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
			Boolean isMatch = attempt?.draftId == this.draftId;
			return isMatch ? MockEmailsTest.initFailure() : null;
		}
	}

	/** @description Fails every attempt of one operation */
	private class OperationFailure implements MockEmails.ConditionalFailure {
		/** @description The operation to fail */
		private Emails.Operation operation;

		/**
		 * @description Fails every attempt of one operation
		 * @param operation The operation to fail
		 */
		private OperationFailure(Emails.Operation operation) {
			this.operation = operation;
		}

		/**
		 * @description Fails the attempt if it runs the operation
		 * @param attempt The attempt
		 * @return The error, or null
		 */
		public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
			Boolean isMatch = attempt?.request?.operation == this.operation;
			return isMatch ? MockEmailsTest.initFailure() : null;
		}
	}
}
