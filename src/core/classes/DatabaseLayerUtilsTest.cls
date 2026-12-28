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
	private static void shouldCheckEachLimitAgainstThePlatform() {
		List<DatabaseLayer.GovernorLimit> governorLimits = DatabaseLayer.GovernorLimit.values();
		Exception caught;

		Test.startTest();
		try {
			for (DatabaseLayer.GovernorLimit governorLimit : governorLimits) {
				DatabaseLayer.Utils.Limits.check(governorLimit, 0);
			}
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked an operation that spends nothing');
	}

	@IsTest
	private static void shouldAllowTheLastQuery() {
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.QUERIES, Limits.getLimitQueries() - 1);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.check(DatabaseLayer.GovernorLimit.QUERIES, 1);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last query');
	}

	@IsTest
	private static void shouldAllowTheLastDmlRows() {
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.DML_ROWS, Limits.getLimitDmlRows() - 2);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.check(DatabaseLayer.GovernorLimit.DML_ROWS, 2);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last DML rows');
	}

	@IsTest
	private static void shouldBlockAStatementPastTheDmlStatementLimit() {
		Integer usage = Limits.getLimitDmlStatements();
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.DML_STATEMENTS, usage);
		String expected = 'Too many DML statements: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerUtilsTest.check(DatabaseLayer.GovernorLimit.DML_STATEMENTS, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockAFetchPastTheFetchCallLimit() {
		Integer usage = Limits.getLimitFetchCallsOnApexCursor();
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.FETCH_CALLS_ON_APEX_CURSOR, usage);
		String expected = 'Too many fetch calls on Apex cursors: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerUtilsTest.check(DatabaseLayer.GovernorLimit.FETCH_CALLS_ON_APEX_CURSOR, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockSubqueriesPastTheAggregateQueryLimit() {
		Integer usage = Limits.getLimitAggregateQueries() - 1;
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.AGGREGATE_QUERIES, usage);
		String expected = 'Too many aggregate queries: ' + (usage + 2);

		Test.startTest();
		Exception caught = DatabaseLayerUtilsTest.check(DatabaseLayer.GovernorLimit.AGGREGATE_QUERIES, 2);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockRowsPastTheQueryRowLimit() {
		Integer usage = Limits.getLimitQueryRows() - 1;
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.QUERY_ROWS, usage);
		String expected = 'Too many query rows: ' + (usage + 2);

		Test.startTest();
		Exception caught = DatabaseLayerUtilsTest.check(DatabaseLayer.GovernorLimit.QUERY_ROWS, 2);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockQueriesPastTheQueryLimit() {
		Integer usage = Limits.getLimitQueries() - 2;
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.QUERIES, usage);
		String expected = 'Too many SOQL queries: ' + (usage + 3);

		Test.startTest();
		Exception caught = DatabaseLayerUtilsTest.check(DatabaseLayer.GovernorLimit.QUERIES, 3);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldAllowTheLastEmailInvocation() {
		Integer usage = Limits.getLimitEmailInvocations() - 1;
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.EMAIL_INVOCATIONS, usage);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.check(DatabaseLayer.GovernorLimit.EMAIL_INVOCATIONS, 1);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last email invocation');
	}

	@IsTest
	private static void shouldBlockAnEmailInvocationPastTheLimit() {
		Integer usage = Limits.getLimitEmailInvocations();
		DatabaseLayerUtilsTest.simulateUsage(DatabaseLayer.GovernorLimit.EMAIL_INVOCATIONS, usage);
		String expected = 'Too many Email Invocations: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerUtilsTest.check(DatabaseLayer.GovernorLimit.EMAIL_INVOCATIONS, 1);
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

	// **** HELPERS **** //
	/**
	 * @description Checks a limit, expecting the check to throw
	 * @param governorLimit The limit to check
	 * @param amount How much of the limit to spend
	 * @return The DatabaseLayer.LimitException the check threw
	 */
	private static Exception check(DatabaseLayer.GovernorLimit governorLimit, Integer amount) {
		Exception caught;
		try {
			DatabaseLayer.Utils.Limits.check(governorLimit, amount);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		return caught;
	}

	/**
	 * @description Simulates the transaction's usage of a limit
	 * @param governorLimit The limit
	 * @param usage The usage to report
	 */
	private static void simulateUsage(DatabaseLayer.GovernorLimit governorLimit, Integer usage) {
		MockDatabase.Limits.simulate();
		MockDatabase.Limits.setUsage(governorLimit, usage);
	}
}
