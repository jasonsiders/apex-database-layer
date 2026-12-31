@IsTest
private class MockDatabaseTest {
	static {
		DatabaseLayer.useMocks();
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldRecordDml() {
		Account account = new Account(Name = 'Test');

		Test.startTest();
		DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Boolean wasInserted = MockDatabase.Dml.INSERTED?.wasProcessed(account);
		Assert.isTrue(wasInserted, 'Did not record the insert');
	}

	@IsTest
	private static void shouldShareEachDmlHistoryWithMockDml() {
		Test.startTest();
		MockDml.State state = MockDatabase.Dml;
		Test.stopTest();

		Assert.isTrue(MockDml.CONVERTED === state?.CONVERTED, 'MockDml.CONVERTED is not shared');
		Assert.isTrue(MockDml.DELETED === state?.DELETED, 'MockDml.DELETED is not shared');
		Assert.isTrue(MockDml.INSERTED === state?.INSERTED, 'MockDml.INSERTED is not shared');
		Assert.isTrue(MockDml.PUBLISHED === state?.PUBLISHED, 'MockDml.PUBLISHED is not shared');
		Assert.isTrue(MockDml.PURGED === state?.PURGED, 'MockDml.PURGED is not shared');
		Assert.isTrue(MockDml.UNDELETED === state?.UNDELETED, 'MockDml.UNDELETED is not shared');
		Assert.isTrue(MockDml.UPDATED === state?.UPDATED, 'MockDml.UPDATED is not shared');
		Assert.isTrue(MockDml.UPSERTED === state?.UPSERTED, 'MockDml.UPSERTED is not shared');
		Assert.isTrue(MockDml.FAILURES === state?.FAILURES, 'MockDml.FAILURES is not shared');
		Assert.isTrue(MockDml.SAVEPOINTS === state?.SAVEPOINTS, 'MockDml.SAVEPOINTS is not shared');
	}

	@IsTest
	private static void shouldEraseDmlHistories() {
		DatabaseLayer.Dml.doInsert(new Account(Name = 'Test'));

		Test.startTest();
		MockDatabase.Dml.eraseAllHistories();
		Test.stopTest();

		Assert.isTrue(MockDatabase.Dml.INSERTED?.getAll()?.isEmpty(), 'Did not erase the insert');
	}

	@IsTest
	private static void shouldFailEveryDmlOperation() {
		Account account = new Account(Name = 'Test');

		Test.startTest();
		MockDatabase.Dml.shouldFail();
		try {
			DatabaseLayer.Dml.doInsert(account);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Test.stopTest();

		Boolean wasInserted = MockDatabase.Dml.INSERTED?.wasProcessed(account);
		Assert.isFalse(wasInserted, 'Recorded a failed insert');
	}

	@IsTest
	private static void shouldFailDmlConditionally() {
		MockDml.ConditionalFailure failure = new MockDatabaseTest.InsertFailure();

		Test.startTest();
		MockDatabase.Dml.shouldFailIf(failure);
		Test.stopTest();

		Assert.areEqual(1, MockDatabase.Dml.FAILURES?.size(), 'Wrong # of failures');
		Assert.isTrue(MockDatabase.Dml.FAILURES?.get(0) === failure, 'Did not add the failure');
	}

	@IsTest
	private static void shouldSucceedAfterFailing() {
		Account account = new Account(Name = 'Test');
		MockDatabase.Dml.shouldFail();

		Test.startTest();
		MockDatabase.Dml.shouldSucceed();
		DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Boolean wasInserted = MockDatabase.Dml.INSERTED?.wasProcessed(account);
		Assert.isTrue(wasInserted, 'Did not record the insert');
	}

	@IsTest
	private static void shouldTrackSavepoints() {
		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		Test.stopTest();

		MockDml.Savepoint mockSavepoint = MockDatabase.Dml.SAVEPOINTS?.get(savepoint);
		Assert.isNotNull(mockSavepoint, 'Did not track the savepoint');
	}

	@IsTest
	private static void shouldRestoreDmlOnRollback() {
		Account account = new Account(Name = 'Test');

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(account);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isTrue(MockDatabase.Dml.INSERTED?.getAll()?.isEmpty(), 'Kept the insert after the savepoint');
	}

	@IsTest
	private static void shouldKeepDmlOnRollbackWhenResetOnRollbackIsOff() {
		Account account = new Account(Name = 'Test');

		Test.startTest();
		MockDatabase.Dml.resetOnRollback = false;
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(account);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isFalse(MockDml.MockDatabase?.resetOnRollback, 'MockDml.MockDatabase.resetOnRollback is not shared');
		Boolean wasInserted = MockDatabase.Dml.INSERTED?.wasProcessed(account);
		Assert.isTrue(wasInserted, 'Rolled back the insert');
	}

	@IsTest
	private static void shouldKeepResetOnRollbackThroughRollbacksAndErases() {
		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		MockDatabase.Dml.resetOnRollback = false;
		DatabaseLayer.Dml.rollback(savepoint);
		MockDatabase.Dml.eraseAllHistories();
		Test.stopTest();

		Assert.isFalse(MockDatabase.Dml.resetOnRollback, 'Turned resetOnRollback back on');
	}

	@IsTest
	private static void shouldKeepDmlWhenARollbackFails() {
		Account account = new Account(Name = 'Test');

		Test.startTest();
		System.Savepoint firstSavepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(account);
		System.Savepoint secondSavepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.rollback(firstSavepoint);
		try {
			// Rolling back the first savepoint invalidated the second
			DatabaseLayer.Dml.rollback(secondSavepoint);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException expected) {
			// As expected...
		}
		Test.stopTest();

		Assert.isTrue(MockDatabase.Dml.INSERTED?.getAll()?.isEmpty(), 'Restored the insert from a failed rollback');
	}

	@IsTest
	private static void shouldResetDml() {
		DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(new Account(Name = 'Test'));
		MockDatabase.Dml.shouldFail();
		MockDatabase.Dml.resetOnRollback = false;

		Test.startTest();
		MockDatabase.reset();
		Test.stopTest();

		Assert.isTrue(MockDatabase.Dml.INSERTED?.getAll()?.isEmpty(), 'Did not erase the insert');
		Assert.isTrue(MockDatabase.Dml.FAILURES?.isEmpty(), 'Did not clear the failures');
		Assert.isTrue(MockDatabase.Dml.SAVEPOINTS?.getAll()?.isEmpty(), 'Did not clear the savepoints');
		Assert.isTrue(MockDatabase.Dml.resetOnRollback, 'Did not turn resetOnRollback back on');
	}

	@IsTest
	private static void shouldRecordSentEmails() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');

		Test.startTest();
		DatabaseLayer.Emails.sendEmail(email);
		Test.stopTest();

		Boolean wasSent = MockDatabase.Emails.SENT?.wasSentTo('jdoe@example.com.invalid');
		Assert.isTrue(wasSent, 'Did not record the email');
		Assert.isTrue(MockEmails.SENT === MockDatabase.Emails.SENT, 'MockEmails.SENT is not shared');
		Assert.isTrue(MockEmails.FAILURES === MockDatabase.Emails.FAILURES, 'MockEmails.FAILURES is not shared');
	}

	@IsTest
	private static void shouldEraseEmailHistory() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		DatabaseLayer.Emails.sendEmail(email);

		Test.startTest();
		MockDatabase.Emails.eraseHistory();
		Test.stopTest();

		Assert.isTrue(MockDatabase.Emails.SENT?.getAll()?.isEmpty(), 'Did not erase the email');
	}

	@IsTest
	private static void shouldFailEveryEmail() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');

		Test.startTest();
		MockDatabase.Emails.shouldFail();
		Emails.SendEmailResult result = DatabaseLayer.Emails.sendEmail(email, false);
		Test.stopTest();

		Assert.isFalse(result?.isSuccess(), 'Did not fail');
	}

	@IsTest
	private static void shouldFailEmailsConditionally() {
		MockEmails.ConditionalFailure failure = new MockDatabaseTest.EmailFailure();

		Test.startTest();
		MockDatabase.Emails.shouldFailIf(failure);
		Test.stopTest();

		Assert.areEqual(1, MockDatabase.Emails.FAILURES?.size(), 'Wrong # of failures');
		Assert.isTrue(MockDatabase.Emails.FAILURES?.get(0) === failure, 'Did not add the failure');
	}

	@IsTest
	private static void shouldSucceedAfterFailingEmails() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		MockDatabase.Emails.shouldFail();

		Test.startTest();
		MockDatabase.Emails.shouldSucceed();
		Emails.SendEmailResult result = DatabaseLayer.Emails.sendEmail(email, false);
		Test.stopTest();

		Assert.isTrue(result?.isSuccess(), 'Did not succeed');
	}

	@IsTest
	private static void shouldKeepEmailsOnRollbackByDefault() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Emails.sendEmail(email);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isFalse(MockDatabase.Emails.resetOnRollback, 'resetOnRollback should be off by default');
		Boolean wasSent = MockDatabase.Emails.SENT?.wasSentTo('jdoe@example.com.invalid');
		Assert.isTrue(wasSent, 'Rolled back the email');
	}

	@IsTest
	private static void shouldRestoreEmailsOnRollbackWhenResetOnRollbackIsOn() {
		MockDatabase.Emails.resetOnRollback = true;
		Messaging.SingleEmailMessage emailBefore = DatabaseLayerTestUtils.initEmail('before@example.com.invalid');
		Messaging.SingleEmailMessage emailAfter = DatabaseLayerTestUtils.initEmail('after@example.com.invalid');
		DatabaseLayer.Emails.sendEmail(emailBefore);
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Emails.sendEmail(emailAfter);
		DatabaseLayer.Emails.sendDraftEmail(draftId);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		MockEmails.EmailHistory sent = MockDatabase.Emails.SENT;
		Boolean wasSentBefore = sent?.wasSentTo('before@example.com.invalid');
		Boolean wasSentAfter = sent?.wasSentTo('after@example.com.invalid');
		Emails.SendEmailResult draftResult = sent?.getDraftResult(draftId);
		Assert.areEqual(1, sent?.getAll()?.size(), 'Wrong # of emails');
		Assert.isTrue(wasSentBefore, 'Rolled back the email before the savepoint');
		Assert.isFalse(wasSentAfter, 'Kept the email after the savepoint');
		Assert.isNull(draftResult, 'Kept the draft after the savepoint');
	}

	@IsTest
	private static void shouldRestoreEmailsOnEachRollbackToTheSameSavepoint() {
		MockDatabase.Emails.resetOnRollback = true;
		Messaging.SingleEmailMessage firstEmail = DatabaseLayerTestUtils.initEmail('first@example.com.invalid');
		Messaging.SingleEmailMessage secondEmail = DatabaseLayerTestUtils.initEmail('second@example.com.invalid');

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Emails.sendEmail(firstEmail);
		DatabaseLayer.Dml.rollback(savepoint);
		DatabaseLayer.Emails.sendEmail(secondEmail);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isTrue(MockDatabase.Emails.SENT?.getAll()?.isEmpty(), 'Kept an email from between the rollbacks');
	}

	@IsTest
	private static void shouldResetEmails() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		DatabaseLayer.Emails.sendEmail(email);
		MockDatabase.Emails.shouldFail();
		MockDatabase.Emails.resetOnRollback = true;

		Test.startTest();
		MockDatabase.reset();
		Test.stopTest();

		Assert.isTrue(MockDatabase.Emails.SENT?.getAll()?.isEmpty(), 'Did not erase the email');
		Assert.isTrue(MockDatabase.Emails.FAILURES?.isEmpty(), 'Did not clear the failures');
		Assert.isFalse(MockDatabase.Emails.resetOnRollback, 'Did not turn resetOnRollback back off');
	}

	@IsTest
	private static void shouldSimulateEveryQuery() {
		Account mockAccount = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		Soql query = DatabaseLayer.Soql.newQuery(Account.SObjectType);

		Test.startTest();
		MockDatabase.Soql.setGlobalMock()?.withResults(new List<Account>{ mockAccount });
		List<Account> results = query?.query();
		Test.stopTest();

		Assert.areEqual(1, results?.size(), 'Did not use the global simulator');
	}

	@IsTest
	private static void shouldResetSoql() {
		Account mockAccount = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		MockDatabase.Soql.setGlobalMock()?.withResults(new List<Account>{ mockAccount });
		Soql query = DatabaseLayer.Soql.newQuery(Account.SObjectType);

		Test.startTest();
		MockDatabase.reset();
		List<Account> results = query?.query();
		Test.stopTest();

		Assert.areEqual(0, results?.size() ?? 0, 'Kept the global simulator');
	}

	@IsTest
	private static void shouldShareTheDuplicateSimulator() {
		Test.startTest();
		MockDuplicates.BaseSimulator simulator = MockDatabase.Duplicates.setMock();
		Test.stopTest();

		Assert.isTrue(MockDatabase.Duplicates.simulator === simulator, 'Did not set the simulator');
		Assert.isTrue(MockDuplicates.simulator === simulator, 'MockDuplicates.simulator is not shared');
	}

	@IsTest
	private static void shouldResetDuplicates() {
		MockDuplicates.BaseSimulator simulator = MockDatabase.Duplicates.setMock();

		Test.startTest();
		MockDatabase.reset();
		Test.stopTest();

		Assert.isTrue(MockDatabase.Duplicates.simulator instanceof MockDuplicates.BaseSimulator, 'No base simulator');
		Assert.isFalse(MockDatabase.Duplicates.simulator === simulator, 'Kept the simulator');
	}

	@IsTest
	private static void shouldGrantPermissions() {
		Test.startTest();
		MockDatabase.Permissions.grant('Example_Permission');
		Test.stopTest();

		Boolean hasPermission = DatabaseLayer.Permissions.hasPermission('Example_Permission');
		Assert.isTrue(hasPermission, 'Did not grant the permission');
	}

	@IsTest
	private static void shouldResetPermissions() {
		MockDatabase.Permissions.grantToAll('Example_Permission');

		Test.startTest();
		MockDatabase.reset();
		Test.stopTest();

		Boolean hasPermission = DatabaseLayer.Permissions.hasPermission('Example_Permission');
		Assert.isFalse(hasPermission, 'Kept the grant');
	}

	@IsTest
	private static void shouldMockCustomMetadata() {
		DatabaseLayerParameter__mdt parameter = new DatabaseLayerParameter__mdt(DeveloperName = 'Example');

		Test.startTest();
		MockDatabase.Cmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(parameter);
		Test.stopTest();

		Cmdt.Repository repository = DatabaseLayer.Cmdt.ofType(DatabaseLayerParameter__mdt.SObjectType);
		SObject instance = repository?.getInstance('Example');
		Assert.isTrue(repository instanceof MockCmdt.Repository, 'Did not mock the type');
		Assert.isNotNull(instance, 'Did not add the record');
	}

	@IsTest
	private static void shouldResetOneCustomMetadataType() {
		MockDatabase.Cmdt.mock(DatabaseLayerParameter__mdt.SObjectType);

		Test.startTest();
		MockDatabase.Cmdt.reset(DatabaseLayerParameter__mdt.SObjectType);
		Test.stopTest();

		Cmdt.Repository repository = DatabaseLayer.Cmdt.ofType(DatabaseLayerParameter__mdt.SObjectType);
		Assert.isFalse(repository instanceof MockCmdt.Repository, 'Kept the mock');
	}

	@IsTest
	private static void shouldResetCustomMetadata() {
		MockDatabase.Cmdt.mock(DatabaseLayerParameter__mdt.SObjectType);

		Test.startTest();
		MockDatabase.reset();
		Test.stopTest();

		Cmdt.Repository repository = DatabaseLayer.Cmdt.ofType(DatabaseLayerParameter__mdt.SObjectType);
		Assert.isFalse(repository instanceof MockCmdt.Repository, 'Kept the mock');
	}

	@IsTest
	private static void shouldNotSimulateLimitsByDefault() {
		Test.startTest();
		DatabaseLayer.Dml.doInsert(new Account(Name = 'Test'));
		Test.stopTest();

		Integer statements = DatabaseLayer.Limits.DML_STATEMENTS.getUsage();
		Assert.areEqual(0, statements, 'Simulated usage without simulate()');
	}

	@IsTest
	private static void shouldSimulateLimitUsage() {
		List<Account> accounts = new List<Account>{ new Account(Name = 'First'), new Account(Name = 'Second') };
		MockDatabase.Soql.setGlobalMock()?.withResults(new List<Account>{});

		Test.startTest();
		MockDatabase.Limits.simulate();
		DatabaseLayer.Dml.doInsert(accounts);
		DatabaseLayer.Soql.newQuery(Account.SObjectType)?.query();
		Test.stopTest();

		Integer statements = DatabaseLayer.Limits.DML_STATEMENTS.getUsage();
		Integer rows = DatabaseLayer.Limits.DML_ROWS.getUsage();
		Integer queries = DatabaseLayer.Limits.QUERIES.getUsage();
		Assert.areEqual(1, statements, 'Wrong statements');
		Assert.areEqual(2, rows, 'Wrong DML rows');
		Assert.areEqual(1, queries, 'Wrong queries');
	}

	@IsTest
	private static void shouldSimulateEmailUsage() {
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		List<String> bodies = new List<String>{ 'First', 'Second' };

		Test.startTest();
		MockDatabase.Limits.simulate();
		DatabaseLayer.Emails.sendEmail(email);
		DatabaseLayer.Emails.renderEmailTemplate(null, null, bodies);
		Test.stopTest();

		Integer invocations = DatabaseLayer.Limits.EMAIL_INVOCATIONS.getUsage();
		Integer queries = DatabaseLayer.Limits.QUERIES.getUsage();
		Assert.areEqual(1, invocations, 'Wrong email invocations');
		Assert.areEqual(2, queries, 'Wrong queries');
	}

	@IsTest
	private static void shouldThrowAtTheSimulatedLimit() {
		Integer maxQueries = Limits.getLimitQueries();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.QUERIES, maxQueries);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Soql.newQuery(Account.SObjectType)?.query();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		String expected = 'Too many SOQL queries: ' + (maxQueries + 1);
		Boolean hasExpectedMessage = caught?.getMessage()?.startsWith(expected);
		Assert.isTrue(hasExpectedMessage, 'Wrong message: ' + caught?.getMessage());
	}

	@IsTest
	private static void shouldNotSpendTheLimitsOfABlockedOperation() {
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_ROWS, Limits.getLimitDmlRows());
		Account account = new Account(Name = 'Test');

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(account);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();

		Integer statements = DatabaseLayer.Limits.DML_STATEMENTS.getUsage();
		Assert.areEqual(0, statements, 'Spent a statement on a blocked insert');
	}

	@IsTest
	private static void shouldNotSpendAnEmailInvocationOnTooManyDrafts() {
		List<Id> draftIds = new List<Id>{};
		for (Integer index = 0; index < 11; index++) {
			Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);
			draftIds?.add(draftId);
		}
		MockDatabase.Limits.simulate();

		Test.startTest();
		try {
			DatabaseLayer.Emails.sendDraftEmail(draftIds);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();

		Integer invocations = DatabaseLayer.Limits.EMAIL_INVOCATIONS.getUsage();
		Assert.areEqual(0, invocations, 'Spent an invocation on a blocked send');
	}

	@IsTest
	private static void shouldNotSpendQueriesOnTooManyBodies() {
		List<String> bodies = new List<String>{};
		for (Integer index = 0; index < 11; index++) {
			bodies?.add('Testing');
		}
		MockDatabase.Limits.simulate();

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderEmailTemplate(null, null, bodies);
			Assert.fail('Did not throw a System.EmailTemplateRenderException');
		} catch (System.EmailTemplateRenderException expected) {
			// As expected...
		}
		Test.stopTest();

		Integer queries = DatabaseLayer.Limits.QUERIES.getUsage();
		Assert.areEqual(0, queries, 'Spent queries on a blocked render');
	}

	@IsTest
	private static void shouldResetLimits() {
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.QUERIES, Limits.getLimitQueries());

		Test.startTest();
		MockDatabase.reset();
		DatabaseLayer.Soql.newQuery(Account.SObjectType)?.query();
		Test.stopTest();

		Integer queries = DatabaseLayer.Limits.QUERIES.getUsage();
		Assert.areEqual(0, queries, 'Kept the simulated usage, or kept simulating');
	}

	// **** HELPER **** //
	/** @description Fails every insert */
	private class InsertFailure implements MockDml.ConditionalFailure {
		/**
		 * @description Fails the record if the operation is an insert
		 * @param operation The DML operation
		 * @param record The record (unused)
		 * @return A System.DmlException for an insert, or null
		 */
		public Exception checkFailure(Dml.Operation operation, SObject record) {
			return (operation == Dml.Operation.DO_INSERT) ? new System.DmlException() : null;
		}
	}

	/** @description Fails every attempt */
	private class EmailFailure implements MockEmails.ConditionalFailure {
		/**
		 * @description Fails the attempt
		 * @param attempt The attempt (unused)
		 * @return An error
		 */
		public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
			return MockEmails.initError(System.StatusCode.UNKNOWN_EXCEPTION, 'Failed');
		}
	}
}
