@IsTest
private class DatabaseLayerUtilsTest {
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
		relationships?.getChildRelationshipFrom(field);
		Object cached = relationships?.describes?.get(Account.SObjectType);

		Test.startTest();
		relationships?.getChildRelationshipFrom(field);
		Test.stopTest();

		Object current = relationships?.describes?.get(Account.SObjectType);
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
	private static void shouldBlockQueriesPastTheQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries() - 2;
		String expected = 'Too many SOQL queries: ' + (fake.queries + 3);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkQueries(3, 0);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldAllowTheLastEmailInvocation() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.emailInvocations = Limits.getLimitEmailInvocations() - 1;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkEmailInvocations();
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last email invocation');
	}

	@IsTest
	private static void shouldBlockAnEmailInvocationPastTheLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.emailInvocations = Limits.getLimitEmailInvocations();
		String expected = 'Too many Email Invocations: ' + (fake.emailInvocations + 1);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkEmailInvocations();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldReturnWhateverMetadataIsDefinedInOrg() {
		String parameterName = 'DmlPreAndPostProcessor';
		String expected = DatabaseLayerParameter__mdt.getInstance(parameterName)?.Value__c;
		DatabaseLayerUtils utils = DatabaseLayer.Utils;

		Test.startTest();
		String result = utils?.getParameter(parameterName);
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Should not retrieve CMDT via SOQL');
		Assert.areEqual(expected, result, 'Wrong DatabaseLayerParameter__mdt value');
	}

	@IsTest
	private static void shouldReturnMockedMetadata() {
		String parameterName = 'Test_123';
		String parameterValue = 'TestValue';
		DatabaseLayerTestUtils.mockParameter(parameterName, parameterValue);

		Test.startTest();
		String result = DatabaseLayer.Utils.getParameter(parameterName);
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Should not retrieve CMDT via SOQL');
		Assert.areEqual(parameterValue, result, 'Wrong parameter value');
	}

	@IsTest
	private static void shouldReturnNullIfMockedEmptyList() {
		// Define an empty mock to ignore any defined DatabaseLayerParameter__mdt records in an org:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);

		Test.startTest();
		String result = DatabaseLayer.Utils.getParameter('DmlPreAndPostProcessor');
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Should not retrieve CMDT via SOQL');
		Assert.isNull(result, 'Should not have returned a parameter value');
	}

	@IsTest
	private static void shouldCreateNewSObjectsFromIds() {
		Id recordId = UserInfo.getUserId();

		Test.startTest();
		SObject record = DatabaseLayer.Utils.SObjects.newSObject(recordId);
		Test.stopTest();

		Assert.isInstanceOfType(record, User.class, 'Did not create a User');
		Assert.areEqual(recordId, record?.Id, 'Wrong Id');
	}

	@IsTest
	private static void shouldNameTheObjectALookupPointsTo() {
		DescribeFieldResult lookupDescribe = Contact.AccountId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookupDescribe);
		Test.stopTest();

		Assert.areEqual('Account', entityName, 'Wrong lookup object');
	}

	@IsTest
	private static void shouldNameTheNameObjectForAPolymorphicLookup() {
		DescribeFieldResult lookupDescribe = Case.OwnerId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookupDescribe);
		Test.stopTest();

		Assert.areEqual('Name', entityName, 'Wrong polymorphic lookup object');
	}

	@IsTest
	private static void shouldNameTheNameObjectForANamePointingLookupToOneObject() {
		// SOQL resolves by isNamePointing, not by how many objects the lookup references
		DescribeFieldResult lookupDescribe = AccountHistory.CreatedById?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookupDescribe);
		Test.stopTest();

		Assert.areEqual('Name', entityName, 'Wrong name-pointing lookup object');
	}

	@IsTest
	private static void shouldNameTheFirstObjectForALookupToSeveralObjects() {
		DescribeFieldResult lookupDescribe = Document.FolderId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookupDescribe);
		Test.stopTest();

		Assert.areEqual('Folder', entityName, 'Wrong multi-object lookup object');
	}

	@IsTest
	private static void shouldNameTheObjectForASelfResolvingLookup() {
		DescribeFieldResult lookupDescribe = ObjectPermissions.ParentId?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(lookupDescribe);
		Test.stopTest();

		Assert.areEqual('PermissionSet', entityName, 'Wrong object for a name-pointing lookup SOQL resolves directly');
	}

	@IsTest
	private static void shouldNameNoObjectForAFieldThatIsNotALookup() {
		DescribeFieldResult fieldDescribe = Account.Name?.getDescribe();

		Test.startTest();
		String entityName = DatabaseLayer.Utils.Schema.toEntityName(fieldDescribe);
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
		DescribeSObjectResult contactDescribe = Contact.SObjectType?.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		SObjectField lookup = DatabaseLayer.Utils.Schema.findLookup(contactDescribe, 'account');
		Test.stopTest();

		Assert.areEqual(Contact.AccountId, lookup, 'Wrong lookup');
	}

	@IsTest
	private static void shouldNotFindALookupByAFieldName() {
		DescribeSObjectResult contactDescribe = Contact.SObjectType?.getDescribe(SObjectDescribeOptions.DEFERRED);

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
		DescribeSObjectResult caseDescribe = Case.SObjectType?.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		List<SObjectField> lookups = DatabaseLayer.Utils.Schema.findLookups(caseDescribe, 'contact.Account.Owner');
		Test.stopTest();

		Assert.areEqual(expected, lookups, 'Wrong lookups');
	}

	@IsTest
	private static void shouldFindLookupsThroughAPolymorphicRelationship() {
		List<SObjectField> expected = new List<SObjectField>{ Case.OwnerId };
		DescribeSObjectResult caseDescribe = Case.SObjectType?.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		List<SObjectField> lookups = DatabaseLayer.Utils.Schema.findLookups(caseDescribe, 'Owner');
		Test.stopTest();

		Assert.areEqual(expected, lookups, 'Wrong lookups');
	}

	@IsTest
	private static void shouldRejectAnUnknownRelationshipInAPath() {
		DescribeSObjectResult caseDescribe = Case.SObjectType?.getDescribe(SObjectDescribeOptions.DEFERRED);

		Test.startTest();
		try {
			DatabaseLayer.Utils.Schema.findLookups(caseDescribe, 'Contact.Bogus');
			Assert.fail('Did not reject an unknown relationship');
		} catch (IllegalArgumentException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldFindNoLookupsForABlankRelationshipPath() {
		DescribeSObjectResult caseDescribe = Case.SObjectType?.getDescribe(SObjectDescribeOptions.DEFERRED);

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
	private static void shouldRejectSystemModeWithoutTheOptIn() {
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.AccessLevels.parseOptedIn('SYSTEM_MODE', 'InvocableSoqlSystemMode');
			Assert.fail('Allowed SYSTEM_MODE without the opt-in');
		} catch (System.IllegalArgumentException error) {
			caught = error;
		}
		Test.stopTest();

		Boolean hasParameterName = caught?.getMessage()?.contains('InvocableSoqlSystemMode');
		Assert.isTrue(hasParameterName, 'Did not name the parameter');
	}

	@IsTest
	private static void shouldAllowSystemModeWithTheOptIn() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');

		Test.startTest();
		System.AccessLevel level = DatabaseLayer.Utils.AccessLevels.parseOptedIn(
			'SYSTEM_MODE',
			'InvocableSoqlSystemMode'
		);
		Test.stopTest();

		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, level, 'Wrong access level');
	}

	@IsTest
	private static void shouldAllowUserModeWithoutTheOptIn() {
		Test.startTest();
		System.AccessLevel level = DatabaseLayer.Utils.AccessLevels.parseOptedIn(null, 'InvocableSoqlSystemMode');
		Test.stopTest();

		Assert.areEqual(System.AccessLevel.USER_MODE, level, 'Did not default to USER_MODE');
	}
}
