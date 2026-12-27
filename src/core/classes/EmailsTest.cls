/** @description Tests Emails against the real Messaging methods, in any org, whatever its email settings */
@IsTest
private class EmailsTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldWrapEachSendEmailResult() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };

		Test.startTest();
		// Not all or nothing, since an org without email access fails the send
		List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmail(emails, false);
		Test.stopTest();

		Assert.areEqual(1, results?.size(), 'Wrong # of results');
		EmailsTest.assertMatchesNative(results?.get(0));
	}

	@IsTest
	private static void shouldThrowWhenAnAllOrNothingSendFails() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		email.setToAddresses(null);
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendEmail(emails);
			Assert.fail('Did not throw a System.EmailException');
		} catch (System.EmailException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isTrue(
			caught?.getMessage()?.startsWith('SendEmail failed. First exception on row 0'),
			'Wrong message: ' + caught
		);
	}

	@IsTest
	private static void shouldBlockADraftSendOfMoreThanTenDrafts() {
		List<Id> draftIds = new List<Id>{};
		for (Integer index = 0; index < 11; index++) {
			Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
			draftIds?.add(draftId);
		}
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendEmailMessage(draftIds, false);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual('Too many emails for request.', caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockASendPastTheEmailInvocationLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.emailInvocations = Limits.getLimitEmailInvocations();
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendEmail(emails, false);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		// Read before stopTest, which restores the limits counted before startTest
		Integer invocations = Limits.getEmailInvocations();
		Test.stopTest();

		Assert.areEqual(0, invocations, 'Sent anyways');
	}

	@IsTest
	private static void shouldWrapEachSendEmailMessageResult() {
		// Without Draft Emails, Messaging.sendEmailMessage throws an uncatchable System.UnexpectedException
		if (EmailsTest.isDraftEmailEnabled()) {
			List<Id> draftIds = EmailsTest.insertDrafts();

			Test.startTest();
			List<Emails.SendEmailResult> results = DatabaseLayer.Emails.sendEmailMessage(draftIds, false);
			Test.stopTest();

			Assert.areEqual(2, results?.size(), 'Wrong # of results');
			EmailsTest.assertMatchesNative(results?.get(0));
			EmailsTest.assertMatchesNative(results?.get(1));
			Assert.isFalse(results?.get(1)?.isSuccess(), 'Sent a draft without a recipient');
		}
	}

	@IsTest
	private static void shouldThrowWhenAnAllOrNothingDraftSendFails() {
		// Without Draft Emails, Messaging.sendEmailMessage throws an uncatchable System.UnexpectedException
		if (EmailsTest.isDraftEmailEnabled()) {
			List<Id> draftIds = EmailsTest.insertDrafts();
			Exception caught;

			Test.startTest();
			try {
				// The docs say sendEmailMessage ignores allOrNothing, but it doesn't
				DatabaseLayer.Emails.sendEmailMessage(draftIds);
				Assert.fail('Did not throw a System.EmailException');
			} catch (System.EmailException error) {
				caught = error;
			}
			Test.stopTest();

			Assert.isTrue(
				caught?.getMessage()?.startsWith('SendEmailMessage failed. First exception on row '),
				'Wrong message: ' + caught
			);
		}
	}

	@IsTest
	private static void shouldBlockADraftSendPastTheEmailInvocationLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.emailInvocations = Limits.getLimitEmailInvocations();
		List<Id> draftIds = new List<Id>{};

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendEmailMessage(draftIds, false);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldReserveSingleEmailCapacityLikeMessaging() {
		String expected = EmailsTest.reserveNatively(false);

		Test.startTest();
		String result;
		try {
			DatabaseLayer.Emails.reserveSingleEmailCapacity(1);
		} catch (Exception error) {
			result = error?.getTypeName();
		}
		Test.stopTest();

		// No access to email throws System.NoAccessException, and a spent daily limit System.HandledException
		Assert.areEqual(expected, result, 'Did not match Messaging');
	}

	@IsTest
	private static void shouldReserveMassEmailCapacityLikeMessaging() {
		String expected = EmailsTest.reserveNatively(true);

		Test.startTest();
		String result;
		try {
			DatabaseLayer.Emails.reserveMassEmailCapacity(1);
		} catch (Exception error) {
			result = error?.getTypeName();
		}
		Test.stopTest();

		// No access to email throws System.NoAccessException, and a spent daily limit System.HandledException
		Assert.areEqual(expected, result, 'Did not match Messaging');
	}

	@IsTest
	private static void shouldWrapEachRenderedBody() {
		Id whoId = UserInfo.getUserId();
		// A division in a merge field is the one input known to return an error, not throw one
		List<String> bodies = new List<String>{ 'Hi {!User.FirstName}', '{!1/0}' };

		Test.startTest();
		List<Emails.RenderEmailTemplateBodyResult> results = DatabaseLayer.Emails.renderEmailTemplate(
			whoId,
			null,
			bodies
		);
		Test.stopTest();

		Assert.areEqual(2, results?.size(), 'Wrong # of results');
		EmailsTest.assertMatchesNative(results?.get(0));
		EmailsTest.assertMatchesNative(results?.get(1));
	}

	@IsTest
	private static void shouldBlockARenderPastTheQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries() - 1;
		List<String> bodies = new List<String>{ 'One query', 'Per body' };
		String expected = 'Too many SOQL queries: ' + (fake.queries + 2);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderEmailTemplate(null, null, bodies);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldRenderAStoredTemplate() {
		EmailTemplate template = EmailsTest.insertTemplate();
		Id whoId = UserInfo.getUserId();

		Test.startTest();
		Messaging.SingleEmailMessage result = DatabaseLayer.Emails.renderStoredEmailTemplate(template?.Id, whoId, null);
		Test.stopTest();

		Assert.areEqual(template?.Id, result?.getTemplateId(), 'Wrong template');
	}

	@IsTest
	private static void shouldRenderAStoredTemplateWithAttachmentOption() {
		EmailTemplate template = EmailsTest.insertTemplate();
		EmailsTest.insertAttachment(template);
		Id whoId = UserInfo.getUserId();
		Messaging.AttachmentRetrievalOption option = Messaging.AttachmentRetrievalOption.METADATA_WITH_BODY;

		Test.startTest();
		Messaging.SingleEmailMessage result = DatabaseLayer.Emails.renderStoredEmailTemplate(
			template?.Id,
			whoId,
			null,
			option
		);
		Test.stopTest();

		Assert.areEqual(template?.Id, result?.getTemplateId(), 'Wrong template');
		List<Messaging.EmailFileAttachment> files = result?.getFileAttachments();
		Assert.areEqual(1, files?.size(), 'Wrong # of attachments');
		Assert.areEqual('Testing', files?.get(0)?.getBody()?.toString(), 'Did not include the attachment body');
	}

	@IsTest
	private static void shouldRenderAStoredTemplateWithoutUpdatingItsUsage() {
		EmailTemplate template = EmailsTest.insertTemplate();
		Id whoId = UserInfo.getUserId();
		Messaging.AttachmentRetrievalOption option = Messaging.AttachmentRetrievalOption.NONE;

		Test.startTest();
		Messaging.SingleEmailMessage result = DatabaseLayer.Emails.renderStoredEmailTemplate(
			template?.Id,
			whoId,
			null,
			option,
			false
		);
		Test.stopTest();

		Assert.areEqual(template?.Id, result?.getTemplateId(), 'Wrong template');
	}

	@IsTest
	private static void shouldThrowWhenAStoredTemplateDoesNotExist() {
		Id templateId = MockRecord.initRecordId(EmailTemplate.SObjectType);

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, null, null);
			Assert.fail('Did not throw a System.EmailTemplateRenderException');
		} catch (System.EmailTemplateRenderException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldBlockAStoredRenderPastTheQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();
		Id templateId = MockRecord.initRecordId(EmailTemplate.SObjectType);

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, null, null);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldExtractAnInboundEmailFromABlob() {
		Blob source = EmailsTest.initRawEmail();

		Test.startTest();
		Messaging.InboundEmail result = DatabaseLayer.Emails.extractInboundEmail(source, false);
		Test.stopTest();

		Assert.areEqual('Hello', result?.subject, 'Wrong subject');
	}

	@IsTest
	private static void shouldExtractAnInboundEmailFromAnAttachment() {
		Messaging.InboundEmail.BinaryAttachment source = new Messaging.InboundEmail.BinaryAttachment();
		source.body = EmailsTest.initRawEmail();
		source.mimeTypeSubType = 'message/rfc822';

		Test.startTest();
		Messaging.InboundEmail result = DatabaseLayer.Emails.extractInboundEmail(source, false);
		Test.stopTest();

		Assert.areEqual('Hello', result?.subject, 'Wrong subject');
	}

	@IsTest
	private static void shouldRunPluginsAroundEachOperation() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initEmailPlugin(pluginName);
		List<String> bodies = new List<String>{ 'Testing' };

		Test.startTest();
		List<Emails.RenderEmailTemplateBodyResult> results = DatabaseLayer.Emails.renderEmailTemplate(
			null,
			null,
			bodies
		);
		Test.stopTest();

		Assert.areEqual(true, results?.get(0)?.getSuccess(), 'Render failed: ' + results?.get(0)?.getErrors());
		DatabaseLayerTestUtils.EmailPluginSpy.assertCalls(1, 0, 1);
	}

	@IsTest
	private static void shouldRunTheErrorPluginWhenAnOperationFails() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initEmailPlugin(pluginName);
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.emailInvocations = Limits.getLimitEmailInvocations();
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

		DatabaseLayerTestUtils.EmailPluginSpy.assertCalls(1, 1, 0);
	}

	// **** HELPER **** //
	/**
	 * @description Checks that a wrapper reads the same values as the Messaging result it wraps
	 * @param result The wrapper
	 */
	private static void assertMatchesNative(Emails.SendEmailResult result) {
		Messaging.SendEmailResult nativeResult = result?.toMessagingType();
		Assert.areEqual(nativeResult?.isSuccess(), result?.isSuccess(), 'Wrong success');
		Assert.areEqual(nativeResult?.getErrors(), result?.getErrors(), 'Wrong errors');
	}

	/**
	 * @description Checks that a wrapper, and each of its errors, read the same values as the Messaging result
	 * @param result The wrapper
	 */
	private static void assertMatchesNative(Emails.RenderEmailTemplateBodyResult result) {
		Messaging.RenderEmailTemplateBodyResult nativeResult = result?.toMessagingType();
		List<Messaging.RenderEmailTemplateError> nativeErrors = nativeResult?.getErrors();
		Assert.areEqual(nativeResult?.getSuccess(), result?.getSuccess(), 'Wrong success');
		Assert.areEqual(nativeResult?.getMergedBody(), result?.getMergedBody(), 'Wrong merged body');
		Assert.areEqual(nativeErrors?.size(), result?.getErrors()?.size(), 'Wrong # of errors');
		for (Integer index = 0; index < (nativeErrors?.size() ?? 0); index++) {
			EmailsTest.assertMatchesNative(result?.getErrors()?.get(index));
		}
	}

	/**
	 * @description Checks that a wrapper reads the same values as the Messaging error it wraps
	 * @param error The wrapper
	 */
	private static void assertMatchesNative(Emails.RenderEmailTemplateError error) {
		Messaging.RenderEmailTemplateError nativeError = error?.toMessagingType();
		Assert.areEqual(nativeError?.getFieldName(), error?.getFieldName(), 'Wrong field name');
		Assert.areEqual(nativeError?.getMessage(), error?.getMessage(), 'Wrong message');
		Assert.areEqual(nativeError?.getOffset(), error?.getOffset(), 'Wrong offset');
		Assert.areEqual(nativeError?.getStatusCode(), error?.getStatusCode(), 'Wrong status code');
	}

	/**
	 * @description Builds a raw email, in the RFC 822 format Messaging.extractInboundEmail parses
	 * @return The raw email
	 */
	private static Blob initRawEmail() {
		List<String> lines = new List<String>{
			'From: jdoe@example.com.invalid',
			'To: jsmith@example.com.invalid',
			'Subject: Hello',
			'',
			'Testing'
		};
		String rawEmail = String.join(lines, '\r\n');
		return Blob.valueOf(rawEmail);
	}

	/**
	 * @description Inserts two draft emails on a case: the first with a recipient, and the second without one
	 * @return The drafts' Ids
	 */
	private static List<Id> insertDrafts() {
		Case parent = new Case(Subject = 'Testing');
		DatabaseLayer.Dml.doInsert(parent);
		// Status 5 is Draft
		EmailMessage draft = new EmailMessage(
			ParentId = parent?.Id,
			Status = '5',
			Subject = 'Testing',
			TextBody = 'Testing',
			ToAddress = 'jdoe@example.com.invalid'
		);
		EmailMessage draftWithoutRecipient = new EmailMessage(
			ParentId = parent?.Id,
			Status = '5',
			Subject = 'Testing',
			TextBody = 'Testing'
		);
		List<EmailMessage> drafts = new List<EmailMessage>{ draft, draftWithoutRecipient };
		DatabaseLayer.Dml.doInsert(drafts);
		return new List<Id>{ draft?.Id, draftWithoutRecipient?.Id };
	}

	/**
	 * @description Inserts a text template in the running user's personal folder
	 * @return The template
	 */
	private static EmailTemplate insertTemplate() {
		EmailTemplate template = new EmailTemplate(
			Body = 'Testing',
			DeveloperName = 'EmailsTest_' + Crypto.getRandomInteger().toString().remove('-'),
			FolderId = UserInfo.getUserId(),
			IsActive = true,
			Name = 'EmailsTest',
			Subject = 'Hi {!User.FirstName}',
			TemplateType = 'text'
		);
		User currentUser = new User(Id = UserInfo.getUserId());
		// In its own context, since a setup object and a non-setup one, ex: an attachment, can't share a transaction
		System.runAs(currentUser) {
			DatabaseLayer.Dml.doInsert(template);
		}
		return template;
	}

	/**
	 * @description Inserts a text attachment on an email template
	 * @param template The email template
	 */
	private static void insertAttachment(EmailTemplate template) {
		Blob body = Blob.valueOf('Testing');
		Attachment attachment = new Attachment(Body = body, Name = 'testing.txt', ParentId = template?.Id);
		DatabaseLayer.Dml.doInsert(attachment);
	}

	/**
	 * @description Draft Emails adds EmailMessage.IsPrivateDraft, which is how Apex can tell the feature is on
	 * @return Whether Messaging.sendEmailMessage can run in this org
	 */
	private static Boolean isDraftEmailEnabled() {
		Map<String, SObjectField> fields = Schema.SObjectType.EmailMessage.fields.getMap();
		return fields?.containsKey('isprivatedraft');
	}

	/**
	 * @description Reserves capacity for one address with Messaging, to compare against Emails
	 * @param isMass True for mass email, false for single email
	 * @return The type of exception Messaging threw, or null
	 */
	private static String reserveNatively(Boolean isMass) {
		String typeName;
		try {
			if (isMass) {
				Messaging.reserveMassEmailCapacity(1);
			} else {
				Messaging.reserveSingleEmailCapacity(1);
			}
		} catch (Exception error) {
			typeName = error?.getTypeName();
		}
		return typeName;
	}
}
