@IsTest
private class DatabaseLayerLoggerTest {
	/** @description Counts reads of CountingRequest.readCount, which JSON.serialize makes */
	private static Integer numRequestReads;

	static {
		DatabaseLayerLoggerTest.numRequestReads = 0;
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldLogDmlOperationsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		Lead record = DatabaseLayerLoggerTest.mockLead();

		Test.startTest();
		DatabaseLayer.Dml.doUpdate(record);
		Test.stopTest();

		Assert.areEqual(2, nebula.entries?.size(), 'Wrong # of entries');
		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('FINEST', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('DML: Processed UPDATE');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Boolean hasResults = message?.contains('Results:');
		Assert.isFalse(hasResults, 'Wrote attached results into the message');
		List<SObject> expectedRecords = new List<SObject>{ record };
		Assert.areEqual(expectedRecords, entry?.get('recordList'), 'Wrong records');
		Assert.isInstanceOfType(entry?.get('databaseResultList'), List<Database.SaveResult>.class, 'Wrong results');
		Assert.isInstanceOfType(entry?.get('tags'), List<String>.class, 'Older Nebula versions need a List<String>');
		List<String> expectedTags = new List<String>{ 'apex-database-layer' };
		Assert.areEqual(expectedTags, entry?.get('tags'), 'Wrong tags');
	}

	@IsTest
	private static void shouldWriteResultsIntoTheMessageForOlderNebulaVersions() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(false);
		Lead record = DatabaseLayerLoggerTest.mockLead();

		Test.startTest();
		DatabaseLayer.Dml.doUpdate(record);
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Boolean hasAttachedResults = entry?.containsKey('databaseResultList');
		Assert.isFalse(hasAttachedResults, 'Attached results Nebula cannot read');
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results into the message: ' + message);
	}

	@IsTest
	private static void shouldIgnoreFrameworkOriginsInNebula() {
		Test.startTest();
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		Test.stopTest();

		List<System.Type> origins = new List<System.Type>{
			DatabaseLayerLogger.class,
			Dml.class,
			Emails.class,
			Soql.class
		};
		for (System.Type origin : origins) {
			Boolean isIgnored = nebula.ignoredOrigins?.contains(origin);
			Assert.isTrue(isIgnored, 'Did not ignore ' + origin);
		}
	}

	@IsTest
	private static void shouldLogFailedDmlToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('ERROR', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('DML: Error processing UPDATE');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.isInstanceOfType(entry?.get('exception'), System.DmlException.class, 'Did not attach the error');
	}

	@IsTest
	private static void shouldLogSoqlRecordsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		Lead record = DatabaseLayerLoggerTest.mockLead();
		List<Lead> records = new List<Lead>{ record };
		MockSoql.setGlobalMock()?.withResults(records);

		Test.startTest();
		DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.query();
		Test.stopTest();

		Assert.areEqual(2, nebula.entries?.size(), 'Wrong # of entries');
		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('FINEST', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('SOQL: Processed QUERY');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.areEqual(records, entry?.get('recordList'), 'Wrong records');
	}

	@IsTest
	private static void shouldWriteOtherSoqlResultsIntoTheNebulaMessage() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.countQuery();
		Test.stopTest();

		Integer lastIndex = nebula.entries?.size() - 1;
		Map<String, Object> entry = nebula.entries?.get(lastIndex);
		String message = (String) entry?.get('message');
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results into the message: ' + message);
		Boolean hasAttachedRecords = entry?.containsKey('recordList');
		Assert.isFalse(hasAttachedRecords, 'Attached a count as records');
	}

	@IsTest
	private static void shouldLogFailedSoqlToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		MockSoql.setGlobalMock()?.withError();

		Test.startTest();
		try {
			DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.query();
			Assert.fail('A System.QueryException was not thrown');
		} catch (System.QueryException expected) {
			// As expected...
		}
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('ERROR', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('SOQL: Error processing QUERY');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.isInstanceOfType(entry?.get('exception'), System.QueryException.class, 'Did not attach the error');
	}

	@IsTest
	private static void shouldLogEmailOperationsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		List<String> bodies = new List<String>{ 'Testing' };

		Test.startTest();
		DatabaseLayer.Emails.renderEmailTemplate(null, null, bodies);
		Test.stopTest();

		Assert.areEqual(2, nebula.entries?.size(), 'Wrong # of entries');
		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('FINEST', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('Emails: Processed RENDER_EMAIL_TEMPLATE');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results into the message: ' + message);
		Boolean hasAttachedResults = entry?.containsKey('databaseResultList');
		Assert.isFalse(hasAttachedResults, 'Attached results that are not Database results');
	}

	@IsTest
	private static void shouldLogFailedEmailOperationsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		MockDatabase.Limits.simulate();
		MockDatabase.Limits.setUsage(DatabaseLayer.GovernorLimit.QUERIES, Limits.getLimitQueries());
		Id templateId = MockRecord.initRecordId(EmailTemplate.SObjectType);

		Test.startTest();
		try {
			DatabaseLayer.Emails.renderStoredEmailTemplate(templateId, null, null);
			Assert.fail('A DatabaseLayer.LimitException was not thrown');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('ERROR', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('Emails: Error processing RENDER_STORED_EMAIL_TEMPLATE');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.isInstanceOfType(
			entry?.get('exception'),
			DatabaseLayer.LimitException.class,
			'Did not attach the error'
		);
	}

	@IsTest
	private static void shouldLogARenderedEmailWithoutItsAttachments() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		Messaging.SingleEmailMessage email = DatabaseLayerTestUtils.initEmail('jdoe@example.com.invalid');
		Messaging.EmailFileAttachment attachment = new Messaging.EmailFileAttachment();
		Blob attachmentBody = Blob.valueOf('AttachmentContent');
		attachment.setBody(attachmentBody);
		email.setFileAttachments(new List<Messaging.EmailFileAttachment>{ attachment });

		Test.startTest();
		DatabaseLayer.Plugins.Emails?.processPostEmail(null, email);
		Test.stopTest();

		String message = (String) nebula.entries?.get(0)?.get('message');
		String encodedAttachment = EncodingUtil.base64Encode(attachmentBody);
		Boolean loggedAttachment = message?.contains(encodedAttachment);
		Assert.isFalse(loggedAttachment, 'Logged the attachment: ' + message);
		Boolean loggedSummary = message?.contains('"numAttachments":1');
		Assert.isTrue(loggedSummary, 'Did not log the summary: ' + message);
	}

	@IsTest
	private static void shouldLogAtConfiguredLevels() {
		DatabaseLayerLoggerTest.mockLogLevels('debug', 'WARN');
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('DEBUG', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('WARN', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldSkipEntriesAtLevelNone() {
		DatabaseLayerLoggerTest.mockLogLevels('NONE', 'ERROR');
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
		Test.stopTest();

		Assert.areEqual(1, nebula.entries?.size(), 'Did not skip the NONE entries');
		Assert.areEqual('ERROR', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong entry');
	}

	@IsTest
	private static void shouldSerializeRequestsIntoTheMessage() {
		DatabaseLayerLogger.DebugOnly logger = new DatabaseLayerLogger.DebugOnly();
		CountingRequest request = new CountingRequest();

		Test.startTest();
		logger.processPreDml(request);
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerLoggerTest.numRequestReads, 'Did not serialize the request');
	}

	@IsTest
	private static void shouldSkipSerializingRequestsAtLevelNone() {
		DatabaseLayerLoggerTest.mockLogLevels('NONE', 'NONE');
		DatabaseLayerLogger.DebugOnly logger = new DatabaseLayerLogger.DebugOnly();

		Test.startTest();
		DatabaseLayerLoggerTest.runDmlHooks(logger);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerLoggerTest.numRequestReads, 'Serialized a request at level NONE');
	}

	@IsTest
	private static void shouldLogAtDefaultLevelsWhenConfiguredLevelsAreInvalid() {
		DatabaseLayerLoggerTest.mockLogLevels('bogus', 'bogus');
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('FINEST', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('ERROR', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldLoadDebugOnlyThroughItsParameter() {
		String debugOnlyName = DatabaseLayerLogger.DebugOnly.class.getName();

		Test.startTest();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(debugOnlyName);
		Test.stopTest();

		Object debugOnly = DatabaseLayer.Plugins.Dml;
		Assert.isInstanceOfType(debugOnly, DatabaseLayerLogger.DebugOnly.class, 'Did not load DebugOnly');
	}

	@IsTest
	private static void shouldLoadNebulaThroughItsParameter() {
		String nebulaName = DatabaseLayerLogger.Nebula.class.getName();

		Test.startTest();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(nebulaName);
		Test.stopTest();

		// Type.newInstance only calls a public no-arg constructor
		Object nebula = DatabaseLayer.Plugins.Dml;
		Assert.isInstanceOfType(nebula, DatabaseLayerLogger.Nebula.class, 'Did not load Nebula');
	}

	@IsTest
	private static void shouldDoNothingWithoutNebula() {
		DatabaseLayerLogger.Nebula logger = new DatabaseLayerLogger.Nebula(null);

		Test.startTest();
		DatabaseLayerLoggerTest.runDmlHooks(logger);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerLoggerTest.numRequestReads, 'Built entries without Nebula');
	}

	// **** HELPER **** //
	/** @description Runs an update that MockDml fails, and catches its DmlException */
	private static void failUpdate() {
		Lead record = DatabaseLayerLoggerTest.mockLead();
		MockDml.shouldFail();
		try {
			DatabaseLayer.Dml.doUpdate(record);
			Assert.fail('A System.DmlException was not thrown');
		} catch (System.DmlException expected) {
			// As expected...
		}
	}

	/**
	 * @description Builds a mock lead with an Id
	 * @return The lead
	 */
	private static Lead mockLead() {
		return (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
	}

	/**
	 * @description Mocks the LoggerPreAndPostLevel and LoggerErrorLevel parameters
	 * @param preAndPostLevel The LoggerPreAndPostLevel value
	 * @param errorLevel The LoggerErrorLevel value
	 */
	private static void mockLogLevels(String preAndPostLevel, String errorLevel) {
		DatabaseLayerTestUtils.mockParameter('LoggerPreAndPostLevel', preAndPostLevel);
		DatabaseLayerTestUtils.mockParameter('LoggerErrorLevel', errorLevel);
	}

	/**
	 * @description Runs each of a logger's DML hooks once, so a test can check that none of them built an entry
	 * @param logger The logger to run
	 */
	private static void runDmlHooks(DatabaseLayerLogger logger) {
		CountingRequest request = new CountingRequest();
		System.DmlException error = new System.DmlException();
		logger?.processPreDml(request);
		logger?.processPostDml(request, null);
		logger?.processDmlError(request, error);
	}

	/**
	 * @description Registers a Nebula logger as every plugin, with a fake CallableLogger in place of Nebula
	 * @param hasIgnoreOrigin Whether the fake has the ignoreOrigin action and databaseResultList argument
	 * @return The fake, which records each call
	 */
	private static FakeCallableLogger useFakeNebula(Boolean hasIgnoreOrigin) {
		FakeCallableLogger nebula = new FakeCallableLogger(hasIgnoreOrigin);
		DatabaseLayer.useMocks();
		DatabaseLayerLogger.Nebula logger = new DatabaseLayerLogger.Nebula(nebula);
		DatabaseLayer.Plugins.Dml = logger;
		DatabaseLayer.Plugins.Emails = logger;
		DatabaseLayer.Plugins.Soql = logger;
		return nebula;
	}

	/** @description A DML request that counts each time JSON.serialize reads it */
	private class CountingRequest extends Dml.Request {
		/** @description Counts each read in DatabaseLayerLoggerTest.numRequestReads */
		public Integer readCount {
			get {
				DatabaseLayerLoggerTest.numRequestReads++;
				return DatabaseLayerLoggerTest.numRequestReads;
			}
		}

		/** @description Creates an update request with no records */
		private CountingRequest() {
			super(Dml.Operation.DO_UPDATE, new List<SObject>{});
		}
	}

	/** @description Stands in for Nebula Logger's CallableLogger, which CI orgs don't have installed */
	private class FakeCallableLogger implements System.Callable {
		/** @description Arguments of each newEntry call */
		public final List<Map<String, Object>> entries;
		/** @description Types passed to each ignoreOrigin call */
		public final List<System.Type> ignoredOrigins;
		/** @description Whether this Nebula version has the ignoreOrigin action and databaseResultList argument */
		private final Boolean hasIgnoreOrigin;

		/**
		 * @description Creates a fake for a Nebula version with or without the ignoreOrigin action
		 * @param hasIgnoreOrigin Whether this Nebula version has the ignoreOrigin action
		 */
		private FakeCallableLogger(Boolean hasIgnoreOrigin) {
			this.entries = new List<Map<String, Object>>{};
			this.ignoredOrigins = new List<System.Type>{};
			this.hasIgnoreOrigin = hasIgnoreOrigin;
		}

		/**
		 * @description Records each call
		 * Like CallableLogger, reports an unknown action as a failure instead of throwing
		 * @param action The CallableLogger action, ex: newEntry
		 * @param arguments The action's named arguments
		 * @return The output map, with isSuccess
		 */
		public Object call(String action, Map<String, Object> arguments) {
			Boolean isNewEntry = action == 'newEntry';
			Boolean isSuccess = isNewEntry || this.hasIgnoreOrigin;
			if (isNewEntry) {
				this.entries?.add(arguments);
			} else if (isSuccess) {
				System.Type origin = (System.Type) arguments?.get('apexType');
				this.ignoredOrigins?.add(origin);
			}
			return new Map<String, Object>{ 'isSuccess' => isSuccess };
		}
	}
}
