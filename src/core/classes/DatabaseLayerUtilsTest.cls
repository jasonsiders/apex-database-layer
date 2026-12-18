@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DatabaseLayerUtilsTest {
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
	private static void shouldAllowOperationsWithinTheTransactionsLimits() {
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkDml(1);
			DatabaseLayer.Utils.Limits.checkFetch();
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked an operation with budget left');
	}

	@IsTest
	private static void shouldAllowTheLastQuery() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries() - 1;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkQueries();
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last query');
	}

	@IsTest
	private static void shouldBlockAQueryPastTheLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();
		Integer expected = fake.queries + 1;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkQueries();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			Assert.areEqual('Too many SOQL queries: ' + expected, error?.getMessage(), 'Wrong message');
		}
		Test.stopTest();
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
	private static void shouldBlockDmlRowsPastTheLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.dmlRows = Limits.getLimitDmlRows() - 1;
		Integer expected = fake.dmlRows + 2;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkDml(2);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			Assert.areEqual('Too many DML rows: ' + expected, error?.getMessage(), 'Wrong message');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldBlockADmlStatementPastTheLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.dmlStatements = Limits.getLimitDmlStatements();
		Integer expected = fake.dmlStatements + 1;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkDml(1);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			Assert.areEqual('Too many DML statements: ' + expected, error?.getMessage(), 'Wrong message');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldBlockAStatementWithoutRowsPastTheLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.dmlStatements = Limits.getLimitDmlStatements();
		Integer expected = fake.dmlStatements + 1;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkDmlStatements();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			Assert.areEqual('Too many DML statements: ' + expected, error?.getMessage(), 'Wrong message');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldBlockAFetchPastTheFetchLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.fetchCalls = Limits.getLimitFetchCallsOnApexCursor();
		Integer expected = fake.fetchCalls + 1;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkFetch();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			String message = 'Too many fetch calls on Apex cursors: ' + expected;
			Assert.areEqual(message, error?.getMessage(), 'Wrong message');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldBlockAFetchPastTheQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();
		Integer expected = fake.queries + 1;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkFetch();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			Assert.areEqual('Too many SOQL queries: ' + expected, error?.getMessage(), 'Wrong message');
		}
		Test.stopTest();
	}
}
