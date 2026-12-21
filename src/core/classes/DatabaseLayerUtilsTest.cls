@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity')
@IsTest
private class DatabaseLayerUtilsTest {
	/** @description Counts reads of CountingRequest.readCount, which JSON.serialize makes **/
	private static Integer numRequestReads = 0;

	// **** TESTS **** //
	@IsTest
	private static void shouldGetChildRelationshipFromLookupField() {
		SObjectField field = Contact.AccountId;

		Test.startTest();
		Schema.ChildRelationship relationship = DatabaseLayer.Utils.ChildRelationships.getChildRelationshipFrom(field);
		Test.stopTest();

		Assert.areEqual(field, relationship?.getField(), 'Relationship does not point to ' + field);
	}

	@IsTest
	private static void shouldGetChildRelationshipFromPolymorphicLookupField() {
		SObjectField field = Task.WhoId; // Polymorphic! Can be a reference to Contact.Tasks OR Lead.Tasks
		SObjectType referenceTo = Lead.SObjectType; // ...in this case, we want Lead.Tasks

		Test.startTest();
		Schema.ChildRelationship relationship = DatabaseLayer.Utils.ChildRelationships.getChildRelationshipFrom(
			field,
			referenceTo
		);
		Test.stopTest();

		Assert.areEqual(field, relationship?.getField(), 'Relationship does not point to ' + field);
	}

	@IsTest
	private static void shouldCacheChildRelationships() {
		// Describing an object's child relationships is expensive, so repeat calls should reuse the cached describe.
		// Asserts on the cache itself, since CPU time is too coarse (1ms) to compare reliably.
		SObjectField field = Contact.AccountId;
		DatabaseLayerUtils.ChildRelationships relationships = DatabaseLayer.Utils.ChildRelationships;
		relationships.getChildRelationshipFrom(field);
		Object cached = relationships.describes.get(Account.SObjectType);

		Test.startTest();
		relationships.getChildRelationshipFrom(field);
		Test.stopTest();

		Object current = relationships.describes.get(Account.SObjectType);
		Assert.isNotNull(cached, 'Did not cache the Account describe');
		Assert.isTrue(cached === current, 'Rebuilt the cached Account describe');
	}

	@IsTest
	private static void shouldReturnNullChildRelationshipIfNotLookupField() {
		SObjectField field = Contact.CreatedDate;

		Test.startTest();
		Schema.ChildRelationship relationship = DatabaseLayer.Utils.ChildRelationships.getChildRelationshipFrom(field);
		Test.stopTest();

		Assert.areEqual(null, relationship, 'Non-lookup field returned a relationship anyways');
	}

	@IsTest
	private static void shouldAllowTheLastQuery() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries() - 1;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkQueries(0);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last query');
	}

	@IsTest
	private static void shouldAllowTheLastDmlRows() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.dmlRows = Limits.getLimitDmlRows() - 2;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkDml(2);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last DML rows');
	}

	@IsTest
	private static void shouldBlockAFetchPastTheQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();
		String expected = 'Too many SOQL queries: ' + (fake.queries + 1);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkFetch(1);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockSubqueriesPastTheAggregateQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.aggregateQueries = Limits.getLimitAggregateQueries() - 1;
		String expected = 'Too many aggregate queries: ' + (fake.aggregateQueries + 2);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkQueries(2);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockAFetchPastTheQueryRowLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queryRows = Limits.getLimitQueryRows() - 1;
		String expected = 'Too many query rows: ' + (fake.queryRows + 2);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkFetch(2);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldReturnWhateverMetadataIsDefinedInOrg() {
		// Verify that getParameter() retrieves real org data without using SOQL:
		String parameterName = 'DmlPreAndPostProcessor';
		String expected = DatabaseLayerParameter__mdt.getInstance(parameterName)?.Value__c;
		DatabaseLayerUtils utils = DatabaseLayer.Utils;

		Test.startTest();
		String result = utils?.getParameter(parameterName);
		Assert.areEqual(0, Limits.getQueries(), 'Should not retrieve CMDT via SOQL');
		Test.stopTest();

		Assert.areEqual(expected, result, 'Wrong DatabaseLayerParameter__mdt value');
	}

	@IsTest
	private static void shouldReturnMockedMetadata() {
		// To force your test to use a specific DatabaseLayerParameter__mdt record, add it to the mock:
		String parameterName = 'Test_123';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = 'TestValue'
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		String result = DatabaseLayer.Utils.getParameter(parameterName);
		Assert.areEqual(0, Limits.getQueries(), 'Should not retrieve CMDT via SOQL');
		Test.stopTest();

		Assert.areEqual(mockParam?.Value__c, result, 'Wrong parameter value');
	}

	@IsTest
	private static void shouldReturnNullIfMockedEmtpyList() {
		// Define an empty mock to ignore any defined DatabaseLayerParameter__mdt records in an org:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);

		Test.startTest();
		String result = DatabaseLayer.Utils.getParameter('DmlPreAndPostProcessor');
		Assert.areEqual(0, Limits.getQueries(), 'Should not retrieve CMDT via SOQL');
		Test.stopTest();

		Assert.isNull(result, 'Should not have returned a parameter value');
	}

	@IsTest
	private static void shouldInitPluginObjectFromCustomMetadata() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = DatabaseLayerTestUtils.SamplePlugin.class.getName()
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Dml.PreAndPostProcessor example = (Dml.PreAndPostProcessor) DatabaseLayer.Utils.Plugins.initPlugin(
			parameterName
		);
		Test.stopTest();

		Assert.isNotNull(example, 'Did not generate an object from CMDT');
	}

	@IsTest
	private static void shouldReturnNullPluginIfPluginNotConstructable() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = 'Soql' // No public 0-arg constructor
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Object plugin = DatabaseLayer.Utils.Plugins.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfPluginInvalid() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = 'not a real object name'
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Object plugin = DatabaseLayer.Utils.Plugins.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfMissingPluginName() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = null
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Object plugin = DatabaseLayer.Utils.Plugins.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfMissingSettingsRecords() {
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);

		Test.startTest();
		Object plugin = DatabaseLayer.Utils.Plugins.initPlugin('DmlPreAndPostProcessor');
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldCreateNewSObjectsFromIds() {
		Id recordId = UserInfo.getUserId();

		Test.startTest();
		SObject record = DatabaseLayer.Utils.SObjects.newSObject(recordId);
		Test.stopTest();

		Assert.isInstanceOfType(record, User.class, 'Did not create a User');
		Assert.areEqual(record?.Id, recordId, 'Wrong Id');
	}

	@IsTest
	private static void shouldNameTheObjectALookupPointsTo() {
		DescribeFieldResult lookup = Contact.AccountId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookup);
		Test.stopTest();

		Assert.areEqual('Account', entityName, 'Wrong lookup object');
	}

	@IsTest
	private static void shouldNameTheNameObjectForAPolymorphicLookup() {
		DescribeFieldResult lookup = Case.OwnerId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookup);
		Test.stopTest();

		Assert.areEqual('Name', entityName, 'Wrong polymorphic lookup object');
	}

	@IsTest
	private static void shouldNameTheNameObjectForANamePointingLookupToOneObject() {
		// SOQL resolves by isNamePointing, not by how many objects the lookup references
		DescribeFieldResult lookup = AccountHistory.CreatedById?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookup);
		Test.stopTest();

		Assert.areEqual('Name', entityName, 'Wrong name-pointing lookup object');
	}

	@IsTest
	private static void shouldNameTheFirstObjectForALookupToSeveralObjects() {
		DescribeFieldResult lookup = Document.FolderId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookup);
		Test.stopTest();

		Assert.areEqual('Folder', entityName, 'Wrong multi-object lookup object');
	}

	@IsTest
	private static void shouldNameTheObjectForASelfResolvingLookup() {
		DescribeFieldResult lookup = ObjectPermissions.ParentId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookup);
		Test.stopTest();

		Assert.areEqual('PermissionSet', entityName, 'Wrong object for a name-pointing lookup SOQL resolves directly');
	}

	@IsTest
	private static void shouldNameNoObjectForAFieldThatIsNotALookup() {
		DescribeFieldResult field = Account.Name?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(field);
		Test.stopTest();

		Assert.isNull(entityName, 'Named an object for a field that is not a lookup');
	}

	@IsTest
	private static void shouldDescribeAnObjectByName() {
		Test.startTest();
		DescribeSObjectResult describe = DatabaseLayer.Utils.Schema.describeObject('Contact');
		Test.stopTest();

		Assert.areEqual(Contact.SObjectType, describe?.getSObjectType(), 'Wrong object');
	}

	@IsTest
	private static void shouldFindALookupByItsRelationshipName() {
		DescribeSObjectResult contactDescribe = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		SObjectField lookup = DatabaseLayer.Utils.Schema.findLookup(contactDescribe, 'account');
		Test.stopTest();

		Assert.areEqual(Contact.AccountId, lookup, 'Wrong lookup');
	}

	@IsTest
	private static void shouldNotFindALookupByAFieldName() {
		DescribeSObjectResult contactDescribe = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		SObjectField lookup = DatabaseLayer.Utils.Schema.findLookup(contactDescribe, 'LastName');
		Test.stopTest();

		Assert.isNull(lookup, 'Found a lookup by a field name, not a relationship name');
	}

	@IsTest
	private static void shouldNotFindALookupWithoutAnObject() {
		Test.startTest();
		SObjectField lookup = DatabaseLayer.Utils.Schema.findLookup(null, 'Account');
		Test.stopTest();

		Assert.isNull(lookup, 'Found a lookup without an object');
	}

	@IsTest
	private static void shouldFindTheLookupsAlongARelationshipPath() {
		List<SObjectField> expected = new List<SObjectField>{ Case.ContactId, Contact.AccountId, Account.OwnerId };
		DescribeSObjectResult caseDescribe = Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		List<SObjectField> lookups = DatabaseLayer.Utils.Schema.findLookups(caseDescribe, 'contact.Account.Owner');
		Test.stopTest();

		Assert.areEqual(expected, lookups, 'Wrong lookups');
	}

	@IsTest
	private static void shouldFindLookupsThroughAPolymorphicRelationship() {
		List<SObjectField> expected = new List<SObjectField>{ Case.OwnerId };
		DescribeSObjectResult caseDescribe = Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		List<SObjectField> lookups = DatabaseLayer.Utils.Schema.findLookups(caseDescribe, 'Owner');
		Test.stopTest();

		Assert.areEqual(expected, lookups, 'Wrong lookups');
	}

	@IsTest
	private static void shouldRejectAnUnknownRelationshipInAPath() {
		DescribeSObjectResult caseDescribe = Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Schema.findLookups(caseDescribe, 'Contact.Bogus');
		} catch (IllegalArgumentException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNotNull(caught, 'Did not reject an unknown relationship');
	}

	@IsTest
	private static void shouldFindNoLookupsForABlankRelationshipPath() {
		DescribeSObjectResult caseDescribe = Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		List<SObjectField> lookups = DatabaseLayer.Utils.Schema.findLookups(caseDescribe, null);
		Test.stopTest();

		Assert.isTrue(lookups?.isEmpty(), 'Found lookups for a blank path');
	}

	@IsTest
	private static void shouldDescribeTheObjectALookupPointsTo() {
		Test.startTest();
		DescribeSObjectResult parent = DatabaseLayer.Utils.Schema.describeParent(Contact.AccountId);
		Test.stopTest();

		Assert.areEqual(Account.SObjectType, parent?.getSObjectType(), 'Wrong parent object');
	}

	@IsTest
	private static void shouldDescribeAnObjectByItsToken() {
		Test.startTest();
		DescribeSObjectResult describe = DatabaseLayer.Utils.Schema.describeObject(Contact.SObjectType);
		Test.stopTest();

		Assert.areEqual(Contact.SObjectType, describe?.getSObjectType(), 'Wrong object');
	}

	@IsTest
	private static void shouldLogDmlOperationsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);
		Lead record = DatabaseLayerUtilsTest.mockLead();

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
		Assert.areEqual(new List<SObject>{ record }, entry?.get('recordList'), 'Wrong records');
		Assert.isInstanceOfType(entry?.get('databaseResultList'), List<Database.SaveResult>.class, 'Wrong results');
		Assert.isInstanceOfType(entry?.get('tags'), List<String>.class, 'Older Nebula versions need a List<String>');
		Assert.areEqual(new List<String>{ 'apex-database-layer' }, entry?.get('tags'), 'Wrong tags');
	}

	@IsTest
	private static void shouldWriteResultsIntoTheMessageForOlderNebulaVersions() {
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(false);
		Lead record = DatabaseLayerUtilsTest.mockLead();

		Test.startTest();
		DatabaseLayer.Dml.doUpdate(record);
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.isFalse(entry?.containsKey('databaseResultList'), 'Attached results Nebula cannot read');
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results into the message: ' + message);
	}

	@IsTest
	private static void shouldIgnoreFrameworkOriginsInNebula() {
		Test.startTest();
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);
		Test.stopTest();

		for (System.Type origin : new List<System.Type>{ Dml.class, Soql.class, DatabaseLayerUtils.class }) {
			Boolean isIgnored = nebula.ignoredOrigins?.contains(origin);
			Assert.isTrue(isIgnored, 'Did not ignore ' + origin);
		}
	}

	@IsTest
	private static void shouldLogFailedDmlToNebula() {
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerUtilsTest.failUpdate();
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
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);
		Lead record = DatabaseLayerUtilsTest.mockLead();
		MockSoql.setGlobalMock()?.withResults(new List<Lead>{ record });

		Test.startTest();
		DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.query();
		Test.stopTest();

		Assert.areEqual(2, nebula.entries?.size(), 'Wrong # of entries');
		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('FINEST', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('SOQL: Processed QUERY');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.areEqual(new List<SObject>{ record }, entry?.get('recordList'), 'Wrong records');
	}

	@IsTest
	private static void shouldWriteOtherSoqlResultsIntoTheNebulaMessage() {
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.countQuery();
		Test.stopTest();

		Integer lastIndex = nebula.entries?.size() - 1;
		Map<String, Object> entry = nebula.entries?.get(lastIndex);
		String message = (String) entry?.get('message');
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results into the message: ' + message);
		Assert.isFalse(entry?.containsKey('recordList'), 'Attached a count as records');
	}

	@IsTest
	private static void shouldLogFailedSoqlToNebula() {
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);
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
	private static void shouldLogAtConfiguredLevels() {
		DatabaseLayerUtilsTest.mockLogLevels('debug', 'WARN');
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerUtilsTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('DEBUG', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('WARN', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldSkipEntriesAtLevelNone() {
		DatabaseLayerUtilsTest.mockLogLevels('NONE', 'ERROR');
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerUtilsTest.failUpdate();
		Test.stopTest();

		Assert.areEqual(1, nebula.entries?.size(), 'Did not skip the NONE entries');
		Assert.areEqual('ERROR', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong entry');
	}

	@IsTest
	private static void shouldSerializeRequestsIntoTheMessage() {
		DatabaseLayerUtils.DebugLogger logger = new DatabaseLayerUtils.DebugLogger();
		CountingRequest request = new CountingRequest();

		Test.startTest();
		logger.processPreDml(request);
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerUtilsTest.numRequestReads, 'Did not serialize the request');
	}

	@IsTest
	private static void shouldSkipSerializingRequestsAtLevelNone() {
		DatabaseLayerUtilsTest.mockLogLevels('NONE', 'NONE');
		DatabaseLayerUtils.DebugLogger logger = new DatabaseLayerUtils.DebugLogger();
		CountingRequest request = new CountingRequest();
		System.DmlException error = new System.DmlException();

		Test.startTest();
		logger.processPreDml(request);
		logger.processPostDml(request, null);
		logger.processDmlError(request, error);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerUtilsTest.numRequestReads, 'Serialized a request at level NONE');
	}

	@IsTest
	private static void shouldLogAtDefaultLevelsWhenConfiguredLevelsAreInvalid() {
		DatabaseLayerUtilsTest.mockLogLevels('bogus', 'bogus');
		FakeCallableLogger nebula = DatabaseLayerUtilsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerUtilsTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('FINEST', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('ERROR', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldDoNothingWithoutNebula() {
		DatabaseLayerUtils.NebulaLogger logger = new DatabaseLayerUtils.NebulaLogger();
		CountingRequest request = new CountingRequest();
		System.DmlException error = new System.DmlException();

		Test.startTest();
		logger.processPreDml(request);
		logger.processDmlError(request, error);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerUtilsTest.numRequestReads, 'Built entries without Nebula');
	}

	@IsTest
	private static void shouldLogOperationsWithSystemDebug() {
		DatabaseLayerUtilsTest.useLogger(DatabaseLayerUtils.DebugLogger.class);

		Test.startTest();
		List<Lead> leads = DatabaseLayerUtilsTest.updateAndQuery();
		Test.stopTest();

		Assert.isInstanceOfType(DatabaseLayer.Utils.Plugins.Soql, DatabaseLayerUtils.DebugLogger.class, 'Wrong plugin');
		Assert.areEqual(1, leads?.size(), 'Logging interfered with the query');
	}

	@IsTest
	private static void shouldWriteRecordsAndResultsIntoTheDebugMessage() {
		List<String> lines = new List<String>{ 'DML: Processed UPDATE' };
		Lead record = DatabaseLayerUtilsTest.mockLead();
		List<SObject> records = new List<SObject>{ record };
		List<Object> results = new List<Object>{ 'result' };

		Test.startTest();
		String message = new DatabaseLayerUtils.DebugLogger().formatMessage(lines, records, results);
		Test.stopTest();

		Boolean hasRecords = message?.contains('Records:');
		Assert.isTrue(hasRecords, 'Did not write records: ' + message);
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results: ' + message);
	}

	@IsTest
	private static void shouldLoadPluginsWhenTheFrameworkStarts() {
		// Mock before anything touches DatabaseLayer, so its static initializer reads the mock:
		String pluginName = DatabaseLayerUtils.DebugLogger.class.getName();
		DatabaseLayerParameter__mdt param = new DatabaseLayerParameter__mdt(
			DeveloperName = 'DmlPreAndPostProcessor',
			Value__c = pluginName
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(param);

		Test.startTest();
		Dml.PreAndPostProcessor plugin = DatabaseLayer.Utils.Plugins.Dml;
		Test.stopTest();

		Assert.isInstanceOfType(plugin, DatabaseLayerUtils.DebugLogger.class, 'Did not load the plugin');
	}

	@IsTest
	private static void shouldSkipPluginsOfTheWrongType() {
		// Mock before anything touches DatabaseLayer, so its static initializer reads the mock:
		DatabaseLayerParameter__mdt param = new DatabaseLayerParameter__mdt(
			DeveloperName = 'DmlPreAndPostProcessor',
			Value__c = 'Account'
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(param);

		Test.startTest();
		Dml.PreAndPostProcessor plugin = DatabaseLayer.Utils.Plugins.Dml;
		Test.stopTest();

		Assert.isNull(plugin, 'Loaded a plugin of the wrong type');
	}

	// **** HELPER **** //
	/**
	 * @description Runs an update that MockDml fails, and catches its DmlException
	 */
	private static void failUpdate() {
		Lead record = DatabaseLayerUtilsTest.mockLead();
		MockDml.shouldFail();
		try {
			DatabaseLayer.Dml.doUpdate(record);
			Assert.fail('A System.DmlException was not thrown');
		} catch (System.DmlException expected) {
			// As expected...
		}
	}

	/**
	 * @description Runs a mock update and a mock query, so each logger hook runs
	 * @return The leads the query returned
	 */
	private static List<Lead> updateAndQuery() {
		Lead record = DatabaseLayerUtilsTest.mockLead();
		MockSoql.setGlobalMock()?.withResults(new List<Lead>{ record });
		DatabaseLayer.Dml.doUpdate(record);
		return DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.query();
	}

	/**
	 * @description Uses mocks, and registers a logger as both the DML and SOQL plugin
	 * @param loggerType The logger class to register
	 */
	private static void useLogger(System.Type loggerType) {
		String loggerName = loggerType.getName();
		DatabaseLayer.useMocks();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(loggerName);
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
		DatabaseLayerParameter__mdt preAndPostParam = new DatabaseLayerParameter__mdt(
			DeveloperName = 'LoggerPreAndPostLevel',
			Value__c = preAndPostLevel
		);
		DatabaseLayerParameter__mdt errorParam = new DatabaseLayerParameter__mdt(
			DeveloperName = 'LoggerErrorLevel',
			Value__c = errorLevel
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(preAndPostParam)?.add(errorParam);
	}

	/**
	 * @description Registers the NebulaLogger as both plugins, with a fake CallableLogger in place of Nebula
	 * @param isUpstreamReleased Whether the fake has the upstream CallableLogger change
	 * @return The fake, which records each call
	 */
	private static FakeCallableLogger useFakeNebula(Boolean isUpstreamReleased) {
		FakeCallableLogger nebula = new FakeCallableLogger(isUpstreamReleased);
		DatabaseLayerUtils.mockNebulaLogger = nebula;
		DatabaseLayerUtilsTest.useLogger(DatabaseLayerUtils.NebulaLogger.class);
		return nebula;
	}

	/**
	 * @description A DML request that counts each time JSON.serialize reads it
	 */
	private class CountingRequest extends Dml.Request {
		/** @description Counts each read in DatabaseLayerUtilsTest.numRequestReads **/
		public Integer readCount {
			get {
				DatabaseLayerUtilsTest.numRequestReads++;
				return DatabaseLayerUtilsTest.numRequestReads;
			}
		}

		/**
		 * @description Creates an update request with no records
		 */
		private CountingRequest() {
			super(Dml.Operation.DO_UPDATE, new List<SObject>{});
		}
	}

	/**
	 * @description Stands in for Nebula Logger's CallableLogger, which CI orgs don't have installed
	 */
	private class FakeCallableLogger implements System.Callable {
		/** @description Arguments of each newEntry call **/
		public final List<Map<String, Object>> entries;
		/** @description Types passed to each ignoreOrigin call **/
		public final List<System.Type> ignoredOrigins;
		/** @description Whether this Nebula version has the ignoreOrigin action and databaseResultList argument **/
		private final Boolean isUpstreamReleased;

		/**
		 * @description Creates a fake for a Nebula version with or without the upstream CallableLogger change
		 * @param isUpstreamReleased Whether this Nebula version has the ignoreOrigin action
		 */
		private FakeCallableLogger(Boolean isUpstreamReleased) {
			this.entries = new List<Map<String, Object>>{};
			this.ignoredOrigins = new List<System.Type>{};
			this.isUpstreamReleased = isUpstreamReleased;
		}

		/**
		 * @description Records each call. Like CallableLogger, reports an unknown action as a failure instead of throwing
		 * @param action The CallableLogger action, ex: newEntry
		 * @param arguments The action's named arguments
		 * @return The output map, with isSuccess
		 */
		public Object call(String action, Map<String, Object> arguments) {
			Boolean isNewEntry = action == 'newEntry';
			Boolean isSuccess = isNewEntry || this.isUpstreamReleased;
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
