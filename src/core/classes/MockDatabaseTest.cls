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

		Assert.isTrue(MockDatabase.Dml.INSERTED?.wasProcessed(account), 'Did not record the insert');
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

		Assert.isFalse(MockDatabase.Dml.INSERTED?.wasProcessed(account), 'Recorded a failed insert');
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

		Assert.isTrue(MockDatabase.Dml.INSERTED?.wasProcessed(account), 'Did not record the insert');
	}

	@IsTest
	private static void shouldTrackSavepoints() {
		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		Test.stopTest();

		Assert.isNotNull(MockDatabase.Dml.SAVEPOINTS?.get(savepoint), 'Did not track the savepoint');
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
		Assert.isTrue(MockDatabase.Dml.INSERTED?.wasProcessed(account), 'Rolled back the insert');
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

		Assert.isTrue(MockDatabase.Emails.SENT?.wasSentTo('jdoe@example.com.invalid'), 'Did not record the email');
		Assert.isTrue(MockEmails.SENT === MockDatabase.Emails.SENT, 'MockEmails.SENT is not shared');
		Assert.isTrue(MockEmails.FAILURES === MockDatabase.Emails.FAILURES, 'MockEmails.FAILURES is not shared');
	}

	@IsTest
	private static void shouldEraseEmailHistory() {
		DatabaseLayer.Emails.sendEmail(DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid'));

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
		Assert.isTrue(MockDatabase.Emails.SENT?.wasSentTo('jdoe@example.com.invalid'), 'Rolled back the email');
	}

	@IsTest
	private static void shouldRestoreEmailsOnRollbackWhenResetOnRollbackIsOn() {
		MockDatabase.Emails.resetOnRollback = true;
		DatabaseLayer.Emails.sendEmail(DatabaseLayerTestUtils.initEmail('before@example.com.invalid'));
		Id draftId = MockRecord.initRecordId(EmailMessage.SObjectType);

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Emails.sendEmail(DatabaseLayerTestUtils.initEmail('after@example.com.invalid'));
		DatabaseLayer.Emails.sendDraftEmail(draftId);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		MockEmails.EmailHistory sent = MockDatabase.Emails.SENT;
		Assert.areEqual(1, sent?.getAll()?.size(), 'Wrong # of emails');
		Assert.isTrue(sent?.wasSentTo('before@example.com.invalid'), 'Rolled back the email before the savepoint');
		Assert.isFalse(sent?.wasSentTo('after@example.com.invalid'), 'Kept the email after the savepoint');
		Assert.isNull(sent?.getDraftResult(draftId), 'Kept the draft after the savepoint');
	}

	@IsTest
	private static void shouldRestoreEmailsOnEachRollbackToTheSameSavepoint() {
		MockDatabase.Emails.resetOnRollback = true;

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Emails.sendEmail(DatabaseLayerTestUtils.initEmail('first@example.com.invalid'));
		DatabaseLayer.Dml.rollback(savepoint);
		DatabaseLayer.Emails.sendEmail(DatabaseLayerTestUtils.initEmail('second@example.com.invalid'));
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isTrue(MockDatabase.Emails.SENT?.getAll()?.isEmpty(), 'Kept an email from between the rollbacks');
	}

	@IsTest
	private static void shouldResetEmails() {
		DatabaseLayer.Emails.sendEmail(DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid'));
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

		Assert.isTrue(DatabaseLayer.Permissions.hasPermission('Example_Permission'), 'Did not grant the permission');
	}

	@IsTest
	private static void shouldResetPermissions() {
		MockDatabase.Permissions.grantToAll('Example_Permission');

		Test.startTest();
		MockDatabase.reset();
		Test.stopTest();

		Assert.isFalse(DatabaseLayer.Permissions.hasPermission('Example_Permission'), 'Kept the grant');
	}

	@IsTest
	private static void shouldMockCustomMetadata() {
		DatabaseLayerParameter__mdt parameter = new DatabaseLayerParameter__mdt(DeveloperName = 'Example');

		Test.startTest();
		MockDatabase.Cmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(parameter);
		Test.stopTest();

		Cmdt.Repository repository = DatabaseLayer.Cmdt.ofType(DatabaseLayerParameter__mdt.SObjectType);
		Assert.isTrue(repository instanceof MockCmdt.Repository, 'Did not mock the type');
		Assert.isNotNull(repository?.getInstance('Example'), 'Did not add the record');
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

		Integer statements = MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.DML_STATEMENTS);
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

		Assert.areEqual(
			1,
			MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.DML_STATEMENTS),
			'Wrong statements'
		);
		Assert.areEqual(2, MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.DML_ROWS), 'Wrong DML rows');
		Assert.areEqual(1, MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.QUERIES), 'Wrong queries');
	}

	@IsTest
	private static void shouldThrowAtTheSimulatedLimit() {
		Integer maxQueries = Limits.getLimitQueries();
		MockDatabase.Limits.setUsage(DatabaseLayer.GovernorLimit.QUERIES, maxQueries);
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
		Assert.isTrue(caught?.getMessage()?.startsWith(expected), 'Wrong message: ' + caught?.getMessage());
	}

	@IsTest
	private static void shouldResetLimits() {
		MockDatabase.Limits.setUsage(DatabaseLayer.GovernorLimit.QUERIES, Limits.getLimitQueries());

		Test.startTest();
		MockDatabase.reset();
		DatabaseLayer.Soql.newQuery(Account.SObjectType)?.query();
		Test.stopTest();

		Integer queries = MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.QUERIES);
		Assert.areEqual(0, queries, 'Kept the simulated usage, or kept simulating');
	}

	// **** INNER TYPES **** //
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
