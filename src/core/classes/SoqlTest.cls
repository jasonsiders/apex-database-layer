@SuppressWarnings(
	'PMD.ApexUnitTestClassShouldHaveAsserts,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity,PMD.NcssCount'
)
@IsTest
private class SoqlTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldAggregateQuery() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.addSelect(count)?.toSoql();

		Test.startTest();
		List<Soql.AggregateResult> results = soql?.aggregateQuery();
		Test.stopTest();

		Integer expected = Database.countQuery('SELECT COUNT() FROM User');
		Assert.areEqual(1, results?.size(), 'Wrong # of Aggregate Results');
		for (Soql.AggregateResult result : results) {
			Assert.areEqual(expected, result?.get('expr0'), 'Wrong # of users');
		}
	}

	@IsTest
	private static void shouldHandleAggregateQueryErrors() {
		// Calling aggregateQuery() with a non-aggregate query will yield a System.TypeException
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.toSoql();
		Exception caught;

		Test.startTest();
		try {
			soql?.aggregateQuery();
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		String query = soql?.toString();
		Boolean hasQuery = caught?.getMessage()?.contains(query);
		String message =
			'Did not append query to error: ' +
			caught?.getMessage() +
			'\n' +
			caught?.getStackTraceString();
		Assert.isTrue(hasQuery, message);
	}

	@IsTest
	private static void shouldCountQuery() {
		Soql.ParentField field = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addWhere(field, Soql.EQUALS, 'System Administrator')
			?.toSoql();

		Test.startTest();
		Integer results = soql?.countQuery();
		Test.stopTest();

		Integer expected = Database.countQuery(
			'SELECT COUNT() FROM User WHERE Profile.Name = \'System Administrator\''
		);
		Assert.areEqual(expected, results, 'Wrong # of countQuery results');
	}

	@IsTest
	private static void shouldNotModifySelectClausesOnCountQuery() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.Name)
			?.addWhere(User.IsActive, Soql.EQUALS, true)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.toSoql();
		String expected = 'SELECT Id, Name FROM User WHERE IsActive = true';

		Test.startTest();
		Integer count = soql?.countQuery();
		List<User> users = (List<User>) SoqlTest.validateQuery(soql, expected);
		Test.stopTest();

		Integer userCount = users?.size();
		Assert.areEqual(userCount, count, 'Wrong # of countQuery results');
	}

	@IsTest
	private static void shouldHandleCountQueryErrors() {
		SObjectType illegalEntity = null; // Will cause a System.QueryException when run
		Soql soql = DatabaseLayer.Soql.newQuery(illegalEntity)?.toSoql();
		Exception caught;

		Test.startTest();
		try {
			soql?.countQuery();
			Assert.fail('Did not throw a System.QueryException');
		} catch (System.QueryException error) {
			caught = error;
		}
		Test.stopTest();

		Boolean hasQuery = caught?.getMessage()?.contains('Query: [SELECT COUNT() FROM');
		Assert.isTrue(hasQuery, 'Did not append query to the error');
	}

	@IsTest
	private static void shouldGetCursor() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();

		Test.startTest();
		Soql.Cursor cursor = soql?.getCursor();
		Test.stopTest();

		Assert.areNotEqual(null, cursor?.getCursor(), 'Did not return Database.Cursor object');
		Assert.areNotEqual(null, cursor?.getNumRecords(), 'Did not return the number of records');
		List<User> users = cursor?.fetch(0, 1);
		Assert.areEqual(1, users?.size(), 'Wrong # of records fetched from the cursor');
	}

	@IsTest
	private static void shouldHandleCursorQueryErrors() {
		String illegalFieldName = 'abcd'; // Will cause a System.QueryException when run
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(illegalFieldName)?.toSoql();
		Exception caught;

		Test.startTest();
		try {
			soql?.getCursor();
			Assert.fail('Did not throw a System.QueryException');
		} catch (System.QueryException error) {
			caught = error;
		}
		Test.stopTest();

		Boolean hasQuery = caught?.getMessage()?.contains(illegalFieldName);
		Assert.isTrue(hasQuery, 'Did not append query to the error');
	}

	@IsTest
	private static void shouldWrapInvalidCursorFetchErrors() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();

		Test.startTest();
		try {
			// Negative parameters are not allowed!
			soql?.getCursor()?.fetch(0, -1);
			Assert.fail('Did not throw a Soql.InvalidParameterValueException for batch fetch params');
		} catch (Soql.InvalidParameterValueException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldOpenACursorPastTheQueryLimit() {
		// Opening a cursor spends no query; each fetch does
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();

		Test.startTest();
		Soql.Cursor cursor = soql?.getCursor();
		Test.stopTest();

		Assert.isNotNull(cursor?.getCursor(), 'Did not open the cursor');
	}

	@IsTest
	private static void shouldBlockACursorFetchPastTheFetchLimit() {
		Soql.Cursor cursor = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.getCursor();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.fetchCalls = Limits.getLimitFetchCallsOnApexCursor();
		String expected = 'Too many fetch calls on Apex cursors: ' + (fake.fetchCalls + 1);
		Exception caught;

		Test.startTest();
		try {
			cursor?.fetch(0, 1);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldGetQueryLocator() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();

		Test.startTest();
		Soql.QueryLocator locator = soql?.getQueryLocator();
		Test.stopTest();

		Assert.areNotEqual(null, locator?.getLocator(), 'Did not return Database.QueryLocator object');
		Assert.areEqual(soql?.toString(), locator?.getQuery(), 'Unexpected Query');
		Assert.areNotEqual(null, locator?.iterator(), 'Did not return iterator');
	}

	@IsTest
	private static void shouldHandleQueryLocatorErrors() {
		String illegalFieldName = 'abcd'; // Will cause a System.QueryException when run
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(illegalFieldName)?.toSoql();
		Exception caught;

		Test.startTest();
		try {
			soql?.getQueryLocator();
			Assert.fail('Did not throw a System.QueryException');
		} catch (System.QueryException error) {
			caught = error;
		}
		Test.stopTest();

		Boolean hasQuery = caught?.getMessage()?.contains(illegalFieldName);
		Assert.isTrue(hasQuery, 'Did not append query to the error');
	}

	@IsTest
	private static void shouldQueryRecords() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();

		Test.startTest();
		List<User> users = soql?.query();
		Test.stopTest();

		Assert.areEqual(1, users?.size(), 'Wrong # of Users returned');
	}

	@IsTest
	private static void shouldQueryAndMapRecords() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();

		Test.startTest();
		Map<Id, SObject> users = soql?.queryAndMap();
		Test.stopTest();

		Assert.areEqual(1, users?.size(), 'Wrong # of Users returned');
	}

	@IsTest
	private static void shouldQuerySingleRecord() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType);

		Test.startTest();
		User user = (User) soql?.queryFirst();
		Test.stopTest();

		Assert.areNotEqual(null, user, 'No records returned');
	}

	@IsTest
	private static void shouldReturnNullIfNoResults() {
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType);
		// No accounts have been inserted yet, so this shouldn't return anything

		Test.startTest();
		Account account = (Account) soql?.queryFirst();
		Test.stopTest();

		Assert.areEqual(null, account, 'Returned a result anyway? ' + account);
	}

	@IsTest
	private static void shouldHandleQueryErrors() {
		String illegalFieldName = 'abcd'; // Will cause a System.QueryException when run
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(illegalFieldName)?.toSoql();
		Exception caught;

		Test.startTest();
		try {
			soql?.query();
			Assert.fail('Did not throw a System.QueryException');
		} catch (System.QueryException error) {
			caught = error;
		}
		Test.stopTest();

		String query = soql?.toString();
		Boolean hasQuery = caught?.getMessage()?.contains(query);
		Assert.isTrue(hasQuery, 'Did not append query to the error');
	}

	@IsTest
	private static void shouldQueryRecordsAndCastToType() {
		Soql.ParentField profile = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id)?.withAlias('numRecords');
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(profile, 'profileName')
			?.addSelect(count)
			?.addGroupBy(profile)
			?.toSoql();

		Test.startTest();
		List<SampleWrapper> results = (List<SampleWrapper>) soql?.query(List<SampleWrapper>.class);
		Test.stopTest();

		List<AggregateResult> raw = [
			SELECT Profile.Name, COUNT(Id)
			FROM User
			GROUP BY Profile.Name
		];
		Assert.areEqual(raw?.size(), results?.size(), 'Wrong # of results returned');
	}

	@IsTest
	private static void shouldSetAccessLevel() {
		System.AccessLevel level = System.AccessLevel.SYSTEM_MODE;
		Soql.Builder builder = DatabaseLayer.Soql.newQuery(User.SObjectType);

		Test.startTest();
		Soql soql = builder?.setAccessLevel(level)?.toSoql();
		Test.stopTest();

		Assert.areEqual(level, soql?.accessLevel, 'Did not set access level');
	}

	@IsTest
	private static void shouldBindVariableToQuery() {
		Object binder = new Soql.Binder('userId', UserInfo.getUserId());
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.Username)
			?.addWhere(User.Id, Soql.EQUALS, binder)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id, Username FROM User WHERE Id = :userId LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldAddNullWhereConditions() {
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addWhere('Username', Soql.NOT_EQUALS, null)
			?.addWhere(User.ManagerId, Soql.EQUALS, null)
			?.addWhere(profileName, Soql.NOT_EQUALS, null)
			?.toSoql();
		String expected = 'SELECT Id FROM User WHERE Username != null AND ManagerId = null AND Profile.Name != null';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldDeselectAllFields() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.selectAll()?.toSoql();
		Integer numSelected = soql?.selectClauses?.size();
		Soql pending = DatabaseLayer.Soql.newQuery(User.SObjectType)?.selectAll(User.ProfileId)?.toSoql();

		Test.startTest();
		soql?.deselectAll();
		pending?.deselectAll();
		Test.stopTest();

		Assert.isTrue(numSelected > 1, 'Wrong # of SELECT clauses');
		Assert.isTrue(soql?.selectClauses?.isEmpty(), 'Did not clear SELECT clauses');
		Assert.isTrue(pending?.selectClauses?.isEmpty(), 'Did not clear pending parent fields');
	}

	@IsTest
	private static void shouldDeselectSpecificClauses() {
		Soql.ParentField profile = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.addSelect(profile)?.selectAll()?.toSoql();
		Integer numSelected = soql?.selectClauses?.size();

		Test.startTest();
		soql?.deselect(User.Username);
		soql?.deselect(profile);
		Test.stopTest();

		Set<String> fields = new Set<String>(soql?.selectClauses);
		String username = User.Username?.toString();
		String profileName = profile?.toString();
		Boolean hasUsername = fields?.contains(username);
		Boolean hasProfileName = fields?.contains(profileName);
		Assert.isTrue(numSelected > 1, 'Wrong # of SELECT clauses');
		Assert.isFalse(hasUsername, 'Did not deselect Username');
		Assert.isFalse(hasProfileName, 'Did not deselect Profile.Name');
	}

	@IsTest
	private static void shouldSelectAllFields() {
		Set<String> userFields = SObjectType.User?.fields?.getMap()?.keySet();

		Test.startTest();
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll()
			?.toSoql();
		Test.stopTest();

		Assert.areEqual(userFields?.size(), soql?.selectClauses?.size(), 'Wrong # of SELECT clauses');
	}

	@IsTest
	private static void shouldOmitInaccessibleFieldsFromSelectAll() {
		Integer numAllFields = SObjectType.Account?.fields?.getMap()?.size();
		User restrictedUser = SoqlTest.buildRestrictedUser();
		Integer numUserModeFields;
		Integer numSystemModeFields;

		Test.startTest();
		System.runAs(restrictedUser) {
			numUserModeFields = DatabaseLayer.Soql.newQuery(Account.SObjectType)
				?.selectAll()
				?.toSoql()
				?.selectClauses
				?.size();
			numSystemModeFields = DatabaseLayer.Soql.newQuery(Account.SObjectType)
				?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
				?.selectAll()
				?.toSoql()
				?.selectClauses
				?.size();
		}
		Test.stopTest();

		Assert.areEqual(numAllFields, numSystemModeFields, 'SYSTEM_MODE should select every field');
		Assert.isTrue(numUserModeFields < numAllFields, 'USER_MODE should omit inaccessible fields');
	}

	@IsTest
	private static void shouldOmitInaccessibleParentFieldsFromSelectAll() {
		Integer numAccountFields = SObjectType.Account?.fields?.getMap()?.size();
		User restrictedUser = SoqlTest.buildRestrictedUser();
		Set<String> userModeFields;

		Test.startTest();
		System.runAs(restrictedUser) {
			userModeFields = DatabaseLayer.Soql.newQuery(Contact.SObjectType)
				?.selectAll(Contact.AccountId)
				?.toSoql()
				?.selectClauses;
		}
		Test.stopTest();

		Integer numUserModeFields = SoqlTest.countFieldsUnder(userModeFields, 'Account.');
		Assert.isTrue(numUserModeFields < numAccountFields, 'USER_MODE should omit inaccessible parent fields');
	}

	@IsTest
	private static void shouldOmitParentFieldsBehindAnInaccessibleLookup() {
		// The user can read Account.Industry, but not Contact.AccountId, the only way USER_MODE reaches it
		User restrictedUser = SoqlTest.buildUserWithoutAccountLookup();
		Set<String> userModeFields;
		Exception caught;

		Test.startTest();
		System.runAs(restrictedUser) {
			Soql soql = DatabaseLayer.Soql.newQuery(Contact.SObjectType)?.selectAll(Contact.AccountId)?.toSoql();
			userModeFields = soql?.selectClauses;
			try {
				soql?.query();
			} catch (System.QueryException error) {
				caught = error;
			}
		}
		Test.stopTest();

		Integer numAccountFields = SoqlTest.countFieldsUnder(userModeFields, 'Account.');
		Assert.areEqual(0, numAccountFields, 'Selected unreachable fields');
		Assert.isNull(caught, 'USER_MODE query failed: ' + caught?.getMessage());
	}

	@IsTest
	private static void shouldSelectAllParentFields() {
		Integer numContactFields = SObjectType.Contact?.fields?.getMap()?.size();
		Integer numAccountFields = SObjectType.Account?.fields?.getMap()?.size();
		Integer numUserFields = SObjectType.User?.fields?.getMap()?.size();
		List<String> polymorphic = new List<String>{ 'Name' };
		List<DescribeSObjectResult> nameDescribes = Schema.describeSObjects(
			polymorphic,
			SObjectDescribeOptions.DEFERRED
		);
		Integer numNameFields = nameDescribes?.get(0)?.fields?.getMap()?.size();
		Soql.ParentField accountLookup = new Soql.ParentField(Case.ContactId, Contact.AccountId);

		Test.startTest();
		Soql soql = DatabaseLayer.Soql.newQuery(Case.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll(Case.ContactId)
			?.selectAll(accountLookup)
			?.selectAll('CreatedBy')
			?.selectAll(Case.OwnerId)
			?.toSoql();
		List<Case> cases = (List<Case>) soql?.query();
		Test.stopTest();

		Set<String> fields = soql?.selectClauses;
		Integer numContactClauses = SoqlTest.countFieldsUnder(fields, 'Contact.');
		Integer numAccountClauses = SoqlTest.countFieldsUnder(fields, 'Contact.Account.');
		Integer numCreatedByClauses = SoqlTest.countFieldsUnder(fields, 'CreatedBy.');
		Integer numOwnerClauses = SoqlTest.countFieldsUnder(fields, 'Owner.');
		Boolean hasId = fields?.contains('Id');
		Assert.areEqual(numContactFields, numContactClauses, 'Wrong # of Contact fields');
		Assert.areEqual(numAccountFields, numAccountClauses, 'Wrong # of Account fields');
		Assert.areEqual(numUserFields, numCreatedByClauses, 'Wrong # of CreatedBy fields');
		// A polymorphic lookup takes only the fields SOQL allows on one without TYPEOF:
		Assert.areEqual(numNameFields, numOwnerClauses, 'Wrong # of Owner fields');
		Assert.isTrue(hasId, 'Did not keep the Id');
		Assert.isTrue(cases?.isEmpty(), 'Wrong # of cases');
	}

	@IsTest
	private static void shouldSelectAllFieldsOfDistantParents() {
		Test.startTest();
		Soql soql = DatabaseLayer.Soql.newQuery(Case.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll(Case.ContactId, Contact.AccountId)
			?.selectAll(Case.ContactId, Contact.AccountId, Account.OwnerId)
			?.selectAll(Case.ContactId, Contact.AccountId, Account.OwnerId, User.ManagerId)
			?.selectAll(Case.ContactId, Contact.AccountId, Account.OwnerId, User.ManagerId, User.ManagerId)
			?.selectAll(
				Case.ContactId,
				Contact.AccountId,
				Account.OwnerId,
				User.ManagerId,
				User.ManagerId,
				User.ManagerId
			)
			?.toSoql();
		Test.stopTest();

		Set<String> fields = soql?.selectClauses;
		Boolean hasSecondLevel = fields?.contains('Contact.Account.Name');
		Boolean hasThirdLevel = fields?.contains('Contact.Account.Owner.Name');
		Boolean hasFourthLevel = fields?.contains('Contact.Account.Owner.Manager.Name');
		Boolean hasFifthLevel = fields?.contains('Contact.Account.Owner.Manager.Manager.Name');
		Boolean hasSixthLevel = fields?.contains('Contact.Account.Owner.Manager.Manager.Manager.Name');
		Assert.isTrue(hasSecondLevel, 'Missing 2nd level fields');
		Assert.isTrue(hasThirdLevel, 'Missing 3rd level fields');
		Assert.isTrue(hasFourthLevel, 'Missing 4th level fields');
		Assert.isTrue(hasFifthLevel, 'Missing 5th level fields');
		Assert.isTrue(hasSixthLevel, 'Missing 6th level fields');
	}

	@IsTest
	private static void shouldSelectAllParentFieldsWhenTheLookupListChangesAfterward() {
		List<SObjectField> lookups = new List<SObjectField>{ Case.ContactId };
		Soql.ParentField contactLookup = new Soql.ParentField(lookups);
		lookups?.add(Contact.AccountId);

		Test.startTest();
		Soql soql = DatabaseLayer.Soql.newQuery(Case.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll(contactLookup)
			?.toSoql();
		Test.stopTest();

		Set<String> fields = soql?.selectClauses;
		Boolean hasContactField = fields?.contains('Contact.LastName');
		Boolean hasAccountField = fields?.contains('Contact.AccountNumber');
		Assert.isTrue(hasContactField, 'Missing Contact fields');
		Assert.isFalse(hasAccountField, 'Selected Account fields under Contact');
	}

	@IsTest
	private static void shouldRejectSelectAllOfFieldsThatAreNotLookups() {
		Soql.Builder builder = DatabaseLayer.Soql.newQuery(Case.SObjectType);

		Test.startTest();
		Exception tokenError = SoqlTest.catchSelectAll(builder, Case.Subject, null);
		Exception pathError = SoqlTest.catchSelectAll(builder, null, 'Contact.Bogus');
		Exception nullError = SoqlTest.catchSelectAll(builder, null, null);
		Exception blankError = SoqlTest.catchSelectAll(builder, null, '');
		Test.stopTest();

		Assert.isInstanceOfType(tokenError, IllegalArgumentException.class, 'Did not reject a non-lookup field');
		Assert.isInstanceOfType(pathError, IllegalArgumentException.class, 'Did not reject an unknown path');
		// A null path would otherwise select every field of the queried object:
		Assert.isInstanceOfType(nullError, IllegalArgumentException.class, 'Did not reject a null path');
		Assert.isInstanceOfType(blankError, IllegalArgumentException.class, 'Did not reject a blank path');
	}

	@IsTest
	private static void shouldSelectAllFieldsWhenAccessLevelIsSetAfterSelectAll() {
		// selectAll() resolves its fields lazily, so the access level can be set in either order
		Integer numAllFields = SObjectType.Account?.fields?.getMap()?.size();
		User restrictedUser = SoqlTest.buildRestrictedUser();
		Integer numFields;

		Test.startTest();
		System.runAs(restrictedUser) {
			numFields = DatabaseLayer.Soql.newQuery(Account.SObjectType)
				?.selectAll()
				?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
				?.toSoql()
				?.selectClauses
				?.size();
		}
		Test.stopTest();

		Assert.areEqual(numAllFields, numFields, 'Wrong # of SELECT clauses');
	}

	@IsTest
	private static void shouldSelectAllFieldsAtTheLatestAccessLevel() {
		// Adding or removing fields doesn't fix selectAll() to the access level at that moment
		Integer numAllFields = SObjectType.Account?.fields?.getMap()?.size();
		User restrictedUser = SoqlTest.buildRestrictedUser();
		Integer numFields;

		Test.startTest();
		System.runAs(restrictedUser) {
			numFields = DatabaseLayer.Soql.newQuery(Account.SObjectType)
				?.selectAll()
				?.addSelect(Account.Name)
				?.deselect(Account.Description)
				?.deselect(Account.Industry)
				?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
				?.toSoql()
				?.selectClauses
				?.size();
		}
		Test.stopTest();

		Assert.areEqual(numAllFields - 2, numFields, 'SYSTEM_MODE should select all but the deselected');
	}

	@IsTest
	private static void shouldSelectAllFieldsRequestedAfterARead() {
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll()
			?.toSoql();
		// A copy, since selectClauses is live
		Set<String> accountFields = soql?.selectClauses?.clone();

		Test.startTest();
		soql?.selectAll(Account.OwnerId);
		Set<String> withOwnerFields = soql?.selectClauses;
		Test.stopTest();

		Boolean hadOwnerField = accountFields?.contains('Owner.Name');
		Boolean hasOwnerField = withOwnerFields?.contains('Owner.Name');
		Assert.isFalse(hadOwnerField, 'Selected Owner fields before requesting them');
		Assert.isTrue(hasOwnerField, 'Did not select Owner fields requested after a read');
	}

	@IsTest
	private static void shouldSelectAllFieldsAgainAfterDeselect() {
		Test.startTest();
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.selectAll()
			?.deselect(Account.Name)
			?.selectAll()
			?.toSoql();
		Test.stopTest();

		Boolean hasName = soql?.selectClauses?.contains('Name');
		Boolean hasNameTwice = soql?.toString()?.contains('Name, Name');
		Assert.isTrue(hasName, 'selectAll() after deselect should select Name');
		Assert.isFalse(hasNameTwice, 'Selected Name twice');
	}

	@IsTest
	private static void shouldReselectOnlyTheFieldsALaterSelectAllAdds() {
		Test.startTest();
		Soql soql = DatabaseLayer.Soql.newQuery(Case.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll(Case.ContactId, Contact.AccountId)
			?.deselect('Contact.Account.Name')
			?.deselect('Contact.Name')
			?.selectAll(Case.ContactId)
			?.toSoql();
		Test.stopTest();

		Set<String> fields = soql?.selectClauses;
		Boolean hasContactName = fields?.contains('Contact.Name');
		Boolean hasAccountName = fields?.contains('Contact.Account.Name');
		Assert.isTrue(hasContactName, 'selectAll(Case.ContactId) should select Contact.Name again');
		Assert.isFalse(hasAccountName, 'Selected Contact.Account.Name again');
	}

	@IsTest
	private static void shouldKeepAFieldAddedBackAfterDeselectingIt() {
		Test.startTest();
		Set<String> fields = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll()
			?.deselect(Account.Name)
			?.addSelect(Account.Name)
			?.toSoql()
			?.selectClauses;
		Test.stopTest();

		Boolean hasName = fields?.contains('Name');
		Assert.isTrue(hasName, 'Dropped a field added back after deselecting it');
	}

	@IsTest
	private static void shouldSelectAllParentFieldsByPathFromTheLatestObject() {
		// Account and Case both have a Parent relationship, to an Account and a Case
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll('Parent')
			?.toSoql();

		Test.startTest();
		soql?.setFrom(Case.SObjectType);
		Set<String> fields = soql?.selectClauses;
		Test.stopTest();

		Boolean hasCaseParentField = fields?.contains('Parent.Subject');
		Boolean hasAccountParentField = fields?.contains('Parent.Industry');
		Assert.isTrue(hasCaseParentField, 'Did not select the new object\'s parent fields');
		Assert.isFalse(hasAccountParentField, 'Selected the old object\'s parent fields');
	}

	@IsTest
	private static void shouldSelectAllFieldsRemovedFromSelectClausesAgain() {
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.selectAll()?.toSoql();
		soql?.selectClauses?.remove('Name');

		Test.startTest();
		soql?.selectAll();
		Set<String> fields = soql?.selectClauses;
		Test.stopTest();

		Boolean hasName = fields?.contains('Name');
		Assert.isTrue(hasName, 'selectAll() should select a field removed from selectClauses again');
	}

	@IsTest
	private static void shouldReplaceSelectClausesWhenASubclassAssignsThem() {
		Test.startTest();
		Soql soql = new SoqlTest.AssigningSoql();
		Test.stopTest();

		Set<String> expected = new Set<String>{ 'Id', 'Name' };
		Assert.areEqual(expected, soql?.selectClauses, 'Wrong SELECT clauses');
	}

	@IsTest
	private static void shouldNotQuoteRelativeDateLiterals() {
		DatabaseLayerTestUtils.passLiteralsThrough();
		Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
			?.addWhere(Opportunity.CloseDate, Soql.EQUALS, 'THIS_FISCAL_QUARTER')
			?.toSoql();
		String expected = 'SELECT Id FROM Opportunity WHERE CloseDate = THIS_FISCAL_QUARTER';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldNotQuoteParameterizedDateLiterals() {
		DatabaseLayerTestUtils.passLiteralsThrough();
		Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
			?.addWhere(Opportunity.CloseDate, Soql.EQUALS, 'NEXT_N_QUARTERS:2')
			?.toSoql();
		String expected = 'SELECT Id FROM Opportunity WHERE CloseDate = NEXT_N_QUARTERS:2';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldQuoteStringsThatResembleDateLiterals() {
		// Only exact matches against the date literal grammar may bypass quoting
		List<String> values = new List<String>{ 'TODAYS_SPECIAL', 'LAST_N_DAYS', 'NEXT_N_QUARTERS:TWO' };

		Test.startTest();
		List<String> results = SoqlTest.renderNameConditions(values);
		Test.stopTest();

		List<String> expected = new List<String>{
			'Name = \'TODAYS_SPECIAL\'',
			'Name = \'LAST_N_DAYS\'',
			'Name = \'NEXT_N_QUARTERS:TWO\''
		};
		Assert.areEqual(expected, results, 'Did not quote a non-date-literal value');
	}

	@IsTest
	private static void shouldQuoteDateTimeStringsWithTrailingText() {
		DatabaseLayerTestUtils.passLiteralsThrough();
		Soql soql = DatabaseLayer.Soql.newQuery(Case.SObjectType)
			?.addWhere(Case.CreatedDate, Soql.GREATER_THAN, '2024-01-01T00:00:00Z OR IsDeleted = false')
			?.toSoql();
		String expected = 'SELECT Id FROM Case WHERE CreatedDate > \'2024-01-01T00:00:00Z OR IsDeleted = false\'';

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(expected, result, 'Passed text after a DateTime through unquoted');
	}

	@IsTest
	private static void shouldNotQuoteDateTimeStrings() {
		DatabaseLayerTestUtils.passLiteralsThrough();
		List<String> values = new List<String>{
			'2024-01-01T00:00:00Z',
			'2024-01-01T00:00:00.000Z',
			'2024-01-01T00:00:00+05:00'
		};

		Test.startTest();
		List<String> results = SoqlTest.renderNameConditions(values);
		Test.stopTest();

		List<String> expected = new List<String>{
			'Name = 2024-01-01T00:00:00Z',
			'Name = 2024-01-01T00:00:00.000Z',
			'Name = 2024-01-01T00:00:00+05:00'
		};
		Assert.areEqual(expected, results, 'Quoted a DateTime String');
	}

	@IsTest
	private static void shouldQuoteParenthesizedStrings() {
		DatabaseLayerTestUtils.passLiteralsThrough();
		List<String> values = new List<String>{ '(Old) Account', '(Select one from the list)' };

		Test.startTest();
		List<String> results = SoqlTest.renderNameConditions(values);
		Test.stopTest();

		List<String> expected = new List<String>{ 'Name = \'(Old) Account\'', 'Name = \'(Select one from the list)\'' };
		Assert.areEqual(expected, results, 'Passed a parenthesized String through unquoted');
	}

	@IsTest
	private static void shouldRejectSubqueryStringInWhere() {
		Soql.Builder builder = DatabaseLayer.Soql.newQuery(Account.SObjectType);

		Test.startTest();
		try {
			builder?.addWhere(Account.Id, Soql.IN_COLLECTION, '(SELECT AccountId FROM Contact)');
			Assert.fail('Did not throw an Exception');
		} catch (System.IllegalArgumentException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldRejectSubqueryStringInSelect() {
		Soql.Builder builder = DatabaseLayer.Soql.newQuery(Account.SObjectType);

		Test.startTest();
		try {
			builder?.addSelect('Name, (SELECT Id FROM Contacts)');
			Assert.fail('Did not throw an Exception');
		} catch (System.IllegalArgumentException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldQuoteLiteralLookalikesWhenQuotingAllStrings() {
		DatabaseLayerTestUtils.quoteAllStrings();
		List<String> values = new List<String>{
			'TODAY',
			'LAST_N_DAYS:30',
			'2024-01-01T00:00:00Z',
			':North America',
			':)',
			':123',
			':name'
		};

		Test.startTest();
		List<String> results = SoqlTest.renderNameConditions(values);
		Test.stopTest();

		List<String> expected = new List<String>{
			'Name = \'TODAY\'',
			'Name = \'LAST_N_DAYS:30\'',
			'Name = \'2024-01-01T00:00:00Z\'',
			'Name = \':North America\'',
			'Name = \':)\'',
			'Name = \':123\'',
			'Name = :name'
		};
		Assert.areEqual(expected, results, 'Did not quote every String but a bind');
	}

	@IsTest
	private static void shouldNotQuoteInnerQueriesWhenQuotingAllStrings() {
		DatabaseLayerTestUtils.quoteAllStrings();
		Soql.InnerQuery accountIds = new Soql.InnerQuery(Contact.SObjectType)
			?.addSelect(Contact.AccountId)
			?.toInnerQuery();
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addWhere(Account.Id, Soql.IN_COLLECTION, accountIds)
			?.toSoql();
		String expected = 'SELECT Id FROM Account WHERE Id IN (SELECT AccountId FROM Contact)';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldRenderDateLiterals() {
		DatabaseLayerTestUtils.quoteAllStrings();

		Test.startTest();
		for (Soql.DateLiteral literal : Soql.DateLiteral.values()) {
			SoqlTest.validateCloseDate(literal, literal?.name());
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldRenderRelativeDates() {
		DatabaseLayerTestUtils.quoteAllStrings();

		Test.startTest();
		for (Soql.DateUnit unit : Soql.DateUnit.values()) {
			Soql.RelativeDateLiteral last = Soql.RelativeDate.last(2, unit);
			Soql.RelativeDateLiteral next = Soql.RelativeDate.next(2, unit);
			Soql.RelativeDateLiteral ago = Soql.RelativeDate.ago(2, unit);
			SoqlTest.validateCloseDate(last, 'LAST_N_' + unit + ':2');
			SoqlTest.validateCloseDate(next, 'NEXT_N_' + unit + ':2');
			SoqlTest.validateCloseDate(ago, 'N_' + unit + '_AGO:2');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldRejectInvalidRelativeDates() {
		Test.startTest();
		Exception negative = SoqlTest.catchRelativeDate(-1, Soql.DateUnit.DAYS);
		Exception missingNumber = SoqlTest.catchRelativeDate(null, Soql.DateUnit.DAYS);
		Exception missingUnit = SoqlTest.catchRelativeDate(1, null);
		Test.stopTest();

		Type expected = Soql.InvalidParameterValueException.class;
		Assert.isInstanceOfType(negative, expected, 'Accepted a negative number');
		Assert.isInstanceOfType(missingNumber, expected, 'Accepted a null number');
		Assert.isInstanceOfType(missingUnit, expected, 'Accepted a null unit');
	}

	@IsTest
	private static void shouldSelectSpecificFields() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.addSelect(User.FirstName)?.setRowLimit(1)?.toSoql();
		String expected = 'SELECT Id, FirstName FROM User LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectFieldWithAlias() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.ProfileId, 'profile')
			?.addGroupBy(User.ProfileId)
			?.toSoql();
		String expected = 'SELECT ProfileId profile FROM User GROUP BY ProfileId';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectParentFieldWithAlias() {
		Soql.ParentField field = new Soql.ParentField(Account.OwnerId, User.ProfileId);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addSelect(field, 'profile')
			?.addGroupBy(field)
			?.toSoql();
		String expected = 'SELECT Owner.ProfileId profile FROM Account GROUP BY Owner.ProfileId';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectListOfFields() {
		List<SObjectField> fields = new List<SObjectField>{
			Account.Name,
			Account.NumberOfEmployees,
			Account.OwnerId,
			Account.CreatedDate,
			Account.LastModifiedDate
		};
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(fields)?.toSoql();
		String expected = 'SELECT Id, Name, NumberOfEmployees, OwnerId, CreatedDate, LastModifiedDate FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectUpTo5Fields() {
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addSelect(
				Account.Name,
				Account.NumberOfEmployees,
				Account.OwnerId,
				Account.CreatedDate,
				Account.LastModifiedDate
			)
			?.toSoql();
		String expected = 'SELECT Id, Name, NumberOfEmployees, OwnerId, CreatedDate, LastModifiedDate FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectMultipleFields() {
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addSelect(Account.Name, Account.NumberOfEmployees)
			?.toSoql();
		String expected = 'SELECT Id, Name, NumberOfEmployees FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectParentField() {
		Soql.ParentField field = new Soql.ParentField(Opportunity.AccountId, Account.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)?.addSelect(field)?.toSoql();
		String expected = 'SELECT Id, Account.Name FROM Opportunity';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectListOfParentFields() {
		List<Soql.ParentField> fields = new List<Soql.ParentField>{
			new Soql.ParentField(Opportunity.AccountId, Account.Name),
			new Soql.ParentField(Opportunity.AccountId, Account.OwnerId)
		};
		Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)?.addSelect(fields)?.toSoql();
		String expected = 'SELECT Id, Account.Name, Account.OwnerId FROM Opportunity';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectUpTo5ParentFields() {
		Soql.ParentField accountName = new Soql.ParentField(Opportunity.AccountId, Account.Name);
		Soql.ParentField accountOwner = new Soql.ParentField(Opportunity.AccountId, Account.OwnerId);
		Soql.ParentField ownerProfile = new Soql.ParentField(
			Opportunity.AccountId,
			Account.OwnerId,
			User.ProfileId,
			Profile.Name
		);
		Soql.ParentField accountCreated = new Soql.ParentField(Opportunity.AccountId, Account.CreatedDate);
		Soql.ParentField accountModified = new Soql.ParentField(Opportunity.AccountId, Account.LastModifiedDate);
		Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
			?.addSelect(accountName, accountOwner, ownerProfile, accountCreated, accountModified)
			?.toSoql();
		String expected = 'SELECT Id, Account.Name, Account.OwnerId, Account.Owner.Profile.Name, Account.CreatedDate, Account.LastModifiedDate FROM Opportunity';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectMultipleParentFields() {
		Soql.ParentField accountName = new Soql.ParentField(Opportunity.AccountId, Account.Name);
		Soql.ParentField accountOwner = new Soql.ParentField(Opportunity.AccountId, Account.OwnerId);
		Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
			?.addSelect(accountName, accountOwner)
			?.toSoql();
		String expected = 'SELECT Id, Account.Name, Account.OwnerId FROM Opportunity';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectAggregation() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.addSelect(count)?.toSoql();
		String expected = 'SELECT COUNT(Id) FROM User';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectListOfAggregations() {
		Soql.ParentField ownerCreatedDate = new Soql.ParentField(Account.OwnerId, User.CreatedDate);
		List<Soql.Aggregation> aggregations = new List<Soql.Aggregation>{
			new Soql.Aggregation(Soql.Function.COUNT, Account.Id),
			new Soql.Aggregation(Soql.Function.AVG, Account.NumberOfEmployees),
			new Soql.Aggregation(Soql.Function.SUM, Account.NumberOfEmployees),
			new Soql.Aggregation(Soql.Function.MIN, ownerCreatedDate),
			new Soql.Aggregation(Soql.Function.MAX, ownerCreatedDate)
		};
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(aggregations)?.toSoql();
		String expected = 'SELECT COUNT(Id), AVG(NumberOfEmployees), SUM(NumberOfEmployees), MIN(Owner.CreatedDate), MAX(Owner.CreatedDate) FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectUpTo5Aggregations() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, Account.Id);
		Soql.Aggregation total = new Soql.Aggregation(Soql.Function.SUM, Account.NumberOfEmployees);
		Soql.Aggregation minimum = new Soql.Aggregation(Soql.Function.MIN, Account.NumberOfEmployees);
		Soql.Aggregation maximum = new Soql.Aggregation(Soql.Function.MAX, Account.NumberOfEmployees);
		Soql.Aggregation average = new Soql.Aggregation(Soql.Function.AVG, Account.NumberOfEmployees);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addSelect(count, total, minimum, maximum, average)
			?.toSoql();
		String expected = 'SELECT COUNT(Id), SUM(NumberOfEmployees), MIN(NumberOfEmployees), MAX(NumberOfEmployees), AVG(NumberOfEmployees) FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectMultipleAggregations() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, Account.Id);
		Soql.Aggregation total = new Soql.Aggregation(Soql.Function.SUM, Account.NumberOfEmployees);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(count, total)?.toSoql();
		String expected = 'SELECT COUNT(Id), SUM(NumberOfEmployees) FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectSubquery() {
		Soql.Subquery subquery = new Soql.Subquery(User.ProfileId);
		Soql soql = DatabaseLayer.Soql.newQuery(Profile.SObjectType)?.addSelect(subquery)?.setRowLimit(1)?.toSoql();
		String expected = 'SELECT Id, (SELECT Id FROM Users) FROM Profile LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectListOfSubqueries() {
		List<Soql.Subquery> subqueries = new List<Soql.Subquery>{
			new Soql.Subquery(Account.ParentId),
			new Soql.Subquery(Case.AccountId),
			new Soql.Subquery(Contact.AccountId),
			new Soql.Subquery(Opportunity.AccountId),
			new Soql.Subquery(AccountContactRole.AccountId)
		};
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(subqueries)?.toSoql();
		String expected = 'SELECT Id, (SELECT Id FROM ChildAccounts), (SELECT Id FROM Cases), (SELECT Id FROM Contacts), (SELECT Id FROM Opportunities), (SELECT Id FROM AccountContactRoles) FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectUpTo5Subqueries() {
		Soql.Subquery childAccounts = new Soql.Subquery(Account.ParentId);
		Soql.Subquery cases = new Soql.Subquery(Case.AccountId);
		Soql.Subquery contacts = new Soql.Subquery(Contact.AccountId);
		Soql.Subquery opportunities = new Soql.Subquery(Opportunity.AccountId);
		Soql.Subquery contactRoles = new Soql.Subquery(AccountContactRole.AccountId);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addSelect(childAccounts, cases, contacts, opportunities, contactRoles)
			?.toSoql();
		String expected = 'SELECT Id, (SELECT Id FROM ChildAccounts), (SELECT Id FROM Cases), (SELECT Id FROM Contacts), (SELECT Id FROM Opportunities), (SELECT Id FROM AccountContactRoles) FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectMultipleSubqueries() {
		Soql.Subquery childAccounts = new Soql.Subquery(Account.ParentId);
		Soql.Subquery cases = new Soql.Subquery(Case.AccountId);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(childAccounts, cases)?.toSoql();
		String expected = 'SELECT Id, (SELECT Id FROM ChildAccounts), (SELECT Id FROM Cases) FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetQueryScope() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.setScope(Soql.Scope.EVERYTHING)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User USING SCOPE EVERYTHING LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldAddCriteriaToWhereClause() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addWhere(User.IsActive, Soql.EQUALS, true)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User WHERE IsActive = true LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldAddCriteriaWithBindsToWhereClause() {
		Soql.Binder profileName = new Soql.Binder('profileName', 'System Administrator');
		Soql.Binder userId = new Soql.Binder('userId', UserInfo.getUserId());
		Soql.ParentField profileNameField = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addWhere(User.Id, Soql.NOT_EQUALS, userId)
			?.addWhere(profileNameField, Soql.EQUALS, profileName)
			?.toSoql();
		String expected = 'SELECT Id FROM User WHERE Id != :userId AND Profile.Name = :profileName';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldHandleMultipleWhereClauses() {
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addWhere(User.IsActive, Soql.EQUALS, true)
			?.addWhere(profileName, Soql.EQUALS, 'System Administrator')
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User WHERE IsActive = true AND Profile.Name = \'System Administrator\' LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetWhereClauseOuterLogic() {
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addWhere(User.IsActive, Soql.EQUALS, true)
			?.addWhere(profileName, Soql.EQUALS, 'System Administrator')
			?.setOuterWhereLogic(Soql.LogicType.ANY_CONDITIONS)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User WHERE IsActive = true OR Profile.Name = \'System Administrator\' LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetNestedWhereClause() {
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql.ConditionalLogic innerCondition = new Soql.ConditionalLogic()
			?.addCondition(User.FirstName, Soql.EQUALS, 'Jason')
			?.addCondition(profileName, Soql.EQUALS, 'System Administrator')
			?.setLogicType(Soql.LogicType.ANY_CONDITIONS);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addWhere(User.IsActive, Soql.EQUALS, true)
			?.addWhere(innerCondition)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User WHERE IsActive = true AND (FirstName = \'Jason\' OR Profile.Name = \'System Administrator\') LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldRouteWithSecurityEnforcedToUserMode() {
		Soql.Builder builder = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE);

		Test.startTest();
		Soql soql = builder?.withSecurityEnforced()?.toSoql();
		Test.stopTest();

		String queryString = soql?.toString();
		Assert.areEqual(System.AccessLevel.USER_MODE, soql?.accessLevel, 'Did not set access level');
		Assert.areEqual('SELECT Id FROM User', queryString, 'Added a WITH clause');
	}

	@IsTest
	private static void shouldGroupByField() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.ProfileId)
			?.addGroupBy(User.ProfileId)
			?.toSoql();
		String expected = 'SELECT ProfileId FROM User GROUP BY ProfileId';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldAddHavingClause() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.ProfileId)
			?.addGroupBy(User.ProfileId)
			?.addHaving(count, Soql.GREATER_THAN, 1)
			?.toSoql();
		String expected = 'SELECT ProfileId FROM User GROUP BY ProfileId HAVING COUNT(Id) > 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSupportMultipleHavingClauses() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.ProfileId)
			?.addGroupBy(User.ProfileId)
			?.addHaving(count, Soql.GREATER_THAN, 1)
			?.addHaving(count, Soql.LESS_OR_EQUAL, 100)
			?.toSoql();
		String expected = 'SELECT ProfileId FROM User GROUP BY ProfileId HAVING COUNT(Id) > 1 AND COUNT(Id) <= 100';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetOuterHavingLogic() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.ProfileId)
			?.addGroupBy(User.ProfileId)
			?.addHaving(count, Soql.GREATER_THAN, 1)
			?.addHaving(count, Soql.LESS_OR_EQUAL, 100)
			?.setOuterHavingLogic(Soql.LogicType.ANY_CONDITIONS)
			?.toSoql();
		String expected = 'SELECT ProfileId FROM User GROUP BY ProfileId HAVING COUNT(Id) > 1 OR COUNT(Id) <= 100';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetOrderByClause() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addOrderBy(User.CreatedDate, Soql.SortDirection.DESCENDING)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User ORDER BY CreatedDate DESC NULLS LAST LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetOrderByClauseWithParentField() {
		Soql.ParentField field = new Soql.ParentField(Account.OwnerId, User.CreatedDate);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addOrderBy(field, Soql.SortDirection.DESCENDING)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM Account ORDER BY Owner.CreatedDate DESC NULLS LAST LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSupportMultipleOrderByClauses() {
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addOrderBy(profileName, Soql.SortDirection.ASCENDING)
			?.addOrderBy(User.CreatedDate, Soql.SortDirection.DESCENDING)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User ORDER BY Profile.Name ASC NULLS LAST, CreatedDate DESC NULLS LAST LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetRowLimit() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();
		String expected = 'SELECT Id FROM User LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetRowOffset() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowOffset(1)?.setRowLimit(1)?.toSoql();
		String expected = 'SELECT Id FROM User LIMIT 1 OFFSET 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldSetUsage() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.setUsage(Soql.Usage.FOR_VIEW)
			?.setRowLimit(1)
			?.toSoql();
		String expected = 'SELECT Id FROM User LIMIT 1 FOR VIEW';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldComposeFairlyComplexQuery() {
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.FirstName)
			?.addSelect(User.LastName)
			?.addSelect(User.Email)
			?.addWhere(User.IsActive, Soql.EQUALS, true)
			?.addWhere(profileName, Soql.EQUALS, 'System Administrator')
			?.addOrderBy(User.CreatedDate, Soql.SortDirection.ASCENDING)
			?.setRowLimit(1)
			?.toSoql();
		String expected =
			'SELECT Id, FirstName, LastName, Email ' +
			'FROM User ' +
			'WHERE IsActive = true AND Profile.Name = \'System Administrator\' ' +
			'ORDER BY CreatedDate ASC NULLS LAST ' +
			'LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldResetQuery() {
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.FirstName)
			?.addSelect(User.LastName)
			?.addSelect(User.Email)
			?.addWhere(User.IsActive, Soql.EQUALS, true)
			?.addWhere(profileName, Soql.EQUALS, 'System Administrator')
			?.addOrderBy(User.CreatedDate, Soql.SortDirection.ASCENDING)
			?.setRowLimit(1)
			?.toSoql();
		// Callers may have a need to reset the same query object
		soql?.reset()?.setRowLimit(1);
		String expected = 'SELECT Id FROM User LIMIT 1';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldNotSelectIdFromObjectsThatRejectIt() {
		Id userId = UserInfo.getUserId();
		Soql soql = DatabaseLayer.Soql.newQuery(UserRecordAccess.SObjectType)
			?.addSelect(UserRecordAccess.HasReadAccess)
			?.addSelect(UserRecordAccess.RecordId)
			?.addWhere(UserRecordAccess.UserId, Soql.EQUALS, userId)
			?.addWhere(UserRecordAccess.RecordId, Soql.EQUALS, userId)
			?.toSoql();
		String expected =
			'SELECT HasReadAccess, RecordId ' +
			'FROM UserRecordAccess ' +
			'WHERE UserId = \'' +
			userId +
			'\' AND RecordId = \'' +
			userId +
			'\'';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();
	}

	@IsTest
	private static void shouldNotSelectIdFromObjectsThatRejectItAfterReset() {
		// Lower case, since SOQL object names ignore case:
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.setFrom('userrecordaccess')?.toSoql();
		Set<String> selectedBeforeReset = soql?.selectClauses?.clone();

		Test.startTest();
		soql?.addSelect(UserRecordAccess.HasReadAccess)?.reset();
		Test.stopTest();

		Set<String> selectedAfterReset = soql?.selectClauses;
		Assert.areEqual(new Set<String>{}, selectedBeforeReset, 'Selected Id after changing the object');
		Assert.areEqual(new Set<String>{}, selectedAfterReset, 'Selected Id after reset');
	}

	@IsTest
	private static void shouldGenerateInnerQuery() {
		Test.startTest();
		String result = new Soql.InnerQuery(Account.SObjectType)?.addSelect(Account.OwnerId)?.toString();
		Test.stopTest();

		String expected = '(SELECT OwnerId FROM Account)';
		Assert.areEqual(expected, result, 'Unexpected inner query output');
	}

	@IsTest
	private static void shouldGenerateSubqueryFromChildRelationship() {
		Schema.ChildRelationship relationship = DatabaseLayer.Utils.ChildRelationships.getChildRelationshipFrom(
			Case.AccountId
		);

		Test.startTest();
		String result = new Soql.Subquery(relationship)?.addSelect(Case.Id)?.toString();
		Test.stopTest();

		String expected = '(SELECT Id FROM Cases)';
		Assert.areEqual(expected, result, 'Unexpected inner query output');
	}

	@IsTest
	private static void shouldGenerateSubqueryFromLookupField() {
		Test.startTest();
		String result = new Soql.Subquery(Case.AccountId)?.addSelect(Case.Id)?.toString();
		Test.stopTest();

		String expected = '(SELECT Id FROM Cases)';
		Assert.areEqual(expected, result, 'Unexpected inner query output');
	}

	@IsTest
	private static void shouldSelectAllFieldsOfSubqueryObject() {
		Integer numCaseFields = SObjectType.Case?.fields?.getMap()?.size();

		Test.startTest();
		Soql.Builder subquery = new Soql.Subquery(Case.AccountId)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll();
		Test.stopTest();

		Boolean isFromRelationship = subquery?.toString()?.endsWith(' FROM Cases)');
		Assert.areEqual(numCaseFields, subquery?.selectClauses?.size(), 'Wrong # of SELECT clauses');
		Assert.isTrue(isFromRelationship, 'Should query the child relationship');
	}

	@IsTest
	private static void shouldSelectAllParentFieldsBySubqueryRelationshipPath() {
		Test.startTest();
		Soql.Builder subquery = new Soql.Subquery(Case.AccountId)
			?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
			?.selectAll('CreatedBy');
		Test.stopTest();

		Boolean hasCreatedByField = subquery?.selectClauses?.contains('CreatedBy.Username');
		Assert.isTrue(hasCreatedByField, 'Should select CreatedBy fields');
	}

	@IsTest
	private static void shouldOutputLogicWithSingleCondition() {
		Soql.ParentField field = new Soql.ParentField(Account.OwnerId, User.ProfileId, Profile.Name);
		Soql.Condition condition = new Soql.Condition(field, Soql.EQUALS, 'System Administrator');

		Test.startTest();
		String result = new Soql.ConditionalLogic()?.addCondition(condition)?.toString();
		Test.stopTest();

		// If only one condition, should just display the inner condition
		String expected = condition?.toString();
		Assert.areEqual(expected, result, 'Unexpected logic output');
	}

	@IsTest
	private static void shouldOutputLogicWithMultipleConditions() {
		Soql.ParentField ownerProfileName = new Soql.ParentField(Account.OwnerId, User.ProfileId, Profile.Name);
		Soql.Condition condition1 = new Soql.Condition(Account.Id, Soql.EQUALS, null);
		Soql.Condition condition2 = new Soql.Condition(ownerProfileName, Soql.NOT_EQUALS, 'System Administrator');

		Test.startTest();
		String result = new Soql.ConditionalLogic()?.addCondition(condition1)?.addCondition(condition2)?.toString();
		Test.stopTest();

		String expected = 'Id = null AND Owner.Profile.Name != \'System Administrator\'';
		Assert.areEqual(expected, result, 'Unexpected logic output');
	}

	@IsTest
	private static void shouldOutputOrLogicWithMultipleConditions() {
		Soql.Condition condition1 = new Soql.Condition(Account.Id, Soql.EQUALS, null);
		Soql.Condition condition2 = new Soql.Condition(Account.OwnerId, Soql.NOT_EQUALS, null);

		Test.startTest();
		String result = new Soql.ConditionalLogic()
			?.addCondition(condition1)
			?.addCondition(condition2)
			?.setLogicType(Soql.LogicType.ANY_CONDITIONS)
			?.toString();
		Test.stopTest();

		String expected = 'Id = null OR OwnerId != null';
		Assert.areEqual(expected, result, 'Unexpected logic output');
	}

	@IsTest
	private static void shouldOutputNestedConditionalLogic() {
		Soql.Condition idCondition = new Soql.Condition(Account.Id, Soql.EQUALS, null);
		Soql.Condition ownerCondition = new Soql.Condition(Account.OwnerId, Soql.NOT_EQUALS, null);
		Soql.ConditionalLogic nested = new Soql.ConditionalLogic()
			?.addCondition(idCondition)
			?.addCondition(ownerCondition)
			?.setLogicType(Soql.LogicType.ANY_CONDITIONS);
		Soql.Condition otherCondition = new Soql.Condition(Account.Name, Soql.STARTS_WITH, 'test');

		Test.startTest();
		String result = new Soql.ConditionalLogic()?.addCondition(nested)?.addCondition(otherCondition)?.toString();
		Test.stopTest();

		String expected = '(Id = null OR OwnerId != null) AND Name LIKE \'test%\'';
		Assert.areEqual(expected, result, 'Unexpected logic output');
	}

	@IsTest
	private static void shouldOutputBooleanCondition() {
		Object value = true;
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id = true';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputBooleanListCondition() {
		Object value = new List<Boolean>{ true, false };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (true, false)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputBooleanSetCondition() {
		Object value = new Set<Boolean>{ true, false };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (true, false)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDateCondition() {
		Object value = Date.newInstance(2024, 3, 15);
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id = 2024-03-15';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDateConditionAheadOfGmt() {
		// Local midnight in a time zone ahead of GMT is the previous day in GMT
		User tokyoUser = DatabaseLayerTestUtils.insertUser('Standard User');
		tokyoUser.TimeZoneSidKey = 'Asia/Tokyo';
		update tokyoUser;
		Object value = Date.newInstance(2024, 3, 15);
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);
		String result;

		Test.startTest();
		System.runAs(tokyoUser) {
			result = condition?.toString();
		}
		Test.stopTest();

		String expected = 'Id = 2024-03-15';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDateListCondition() {
		Object value = new List<Date>{ Date.newInstance(2024, 3, 15), Date.newInstance(2024, 4, 15) };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (2024-03-15, 2024-04-15)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDateSetCondition() {
		Object value = new Set<Date>{ Date.newInstance(2024, 3, 15), Date.newInstance(2024, 4, 15) };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (2024-03-15, 2024-04-15)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDateTimeCondition() {
		DateTime now = DateTime.now();
		Object value = now;
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String dateTimeFormat = 'yyyy-MM-dd\'T\'HH:mm:ss\'Z\'';
		String expected = 'Id = ' + now?.formatGmt(dateTimeFormat);
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDateTimeListCondition() {
		DateTime firstDateTime = DateTime.now();
		DateTime secondDateTime = DateTime.now()?.addDays(30);
		Object value = new List<DateTime>{ firstDateTime, secondDateTime };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String dateTimeFormat = 'yyyy-MM-dd\'T\'HH:mm:ss\'Z\'';
		List<String> dateTimeStrings = new List<String>{
			firstDateTime?.formatGmt(dateTimeFormat),
			secondDateTime?.formatGmt(dateTimeFormat)
		};
		String expected = 'Id IN (' + String.join(dateTimeStrings, ', ') + ')';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDateTimeSetCondition() {
		DateTime firstDateTime = DateTime.now();
		DateTime secondDateTime = DateTime.now()?.addDays(30);
		Object value = new Set<DateTime>{ firstDateTime, secondDateTime };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String dateTimeFormat = 'yyyy-MM-dd\'T\'HH:mm:ss\'Z\'';
		List<String> dateTimeStrings = new List<String>{
			firstDateTime?.formatGmt(dateTimeFormat),
			secondDateTime?.formatGmt(dateTimeFormat)
		};
		String expected = 'Id IN (' + String.join(dateTimeStrings, ', ') + ')';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDecimalCondition() {
		Object value = 123.45;
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id = 123.45';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDecimalListCondition() {
		Object value = new List<Decimal>{ 123.45, 987.65 };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (123.45, 987.65)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputDecimalSetCondition() {
		Object value = new Set<Decimal>{ 123.45, 987.65 };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (123.45, 987.65)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputIdCondition() {
		Object value = UserInfo.getUserId();
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id = \'' + UserInfo.getUserId() + '\'';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputIdListCondition() {
		Id mockAccountId = SObjectType.Account.getKeyPrefix() + '0'?.repeat(15);
		Object value = new List<Id>{ UserInfo.getUserId(), mockAccountId };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (\'' + UserInfo.getUserId() + '\', \'' + mockAccountId + '\')';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputIdSetCondition() {
		Id mockAccountId = SObjectType.Account.getKeyPrefix() + '0'?.repeat(15);
		Object value = new Set<Id>{ UserInfo.getUserId(), mockAccountId };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (\'' + UserInfo.getUserId() + '\', \'' + mockAccountId + '\')';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputIntegerCondition() {
		Object value = 123;
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id = 123';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputIntegerListCondition() {
		Object value = new List<Integer>{ 123, 456 };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (123, 456)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputIntegerSetCondition() {
		Object value = new Set<Integer>{ 123, 456 };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (123, 456)';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputStringCondition() {
		Object value = 'foo';
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id = \'foo\'';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputStringListCondition() {
		Object value = new List<String>{ 'foo', 'bar' };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (\'foo\', \'bar\')';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputStringSetCondition() {
		Object value = new List<String>{ 'foo', 'bar' };
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN (\'foo\', \'bar\')';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputNullCondition() {
		Object value = null;
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.EQUALS, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id = null';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputBindCondition() {
		Object value = new Soql.Binder('myList');
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN :myList';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputManualBind() {
		// Alternatively, callers can pass a string variable starting with ":" to indicate a bind
		Object value = ':myList';
		Soql.Condition condition = new Soql.Condition(Account.Id, Soql.IN_COLLECTION, value);

		Test.startTest();
		String result = condition?.toString();
		Test.stopTest();

		String expected = 'Id IN :myList';
		Assert.areEqual(expected, result, 'Unexpected condition output');
	}

	@IsTest
	private static void shouldOutputExactMatchString() {
		Soql.Operator operator = Soql.EQUALS;
		String value = 'foo';

		Test.startTest();
		String result = operator?.processStringValue(value);
		Test.stopTest();

		Assert.areEqual('\'' + value + '\'', result, 'Wrong string value');
	}

	@IsTest
	private static void shouldOutputStartsWithString() {
		Soql.Operator operator = Soql.STARTS_WITH;
		String value = 'foo';

		Test.startTest();
		String result = operator?.processStringValue(value);
		Test.stopTest();

		Assert.areEqual('\'' + value + '%\'', result, 'Wrong string value');
	}

	@IsTest
	private static void shouldOutputEndsWithString() {
		Soql.Operator operator = Soql.ENDS_WITH;
		String value = 'foo';

		Test.startTest();
		String result = operator?.processStringValue(value);
		Test.stopTest();

		Assert.areEqual('\'%' + value + '\'', result, 'Wrong string value');
	}

	@IsTest
	private static void shouldOutputContainsString() {
		Soql.Operator operator = Soql.CONTAINS;
		String value = 'foo';

		Test.startTest();
		String result = operator?.processStringValue(value);
		Test.stopTest();

		Assert.areEqual('\'%' + value + '%\'', result, 'Wrong string value');
	}

	@IsTest
	private static void shouldEscapeWildcardsInLikeValues() {
		// Escaped, a value's % and _ match only themselves, not any characters
		String value = '50%_off';

		Test.startTest();
		String startsWith = Soql.STARTS_WITH?.processStringValue(value);
		String endsWith = Soql.ENDS_WITH?.processStringValue(value);
		String contains = Soql.CONTAINS?.processStringValue(value);
		Test.stopTest();

		Assert.areEqual('\'50\\%\\_off%\'', startsWith, 'Wrong STARTS_WITH value');
		Assert.areEqual('\'%50\\%\\_off\'', endsWith, 'Wrong ENDS_WITH value');
		Assert.areEqual('\'%50\\%\\_off%\'', contains, 'Wrong CONTAINS value');
	}

	@IsTest
	private static void shouldEscapeBackslashBeforeWildcardsInLikeValues() {
		String value = 'a\\%';

		Test.startTest();
		String result = Soql.CONTAINS?.processStringValue(value);
		Test.stopTest();

		Assert.areEqual('\'%a\\\\\\%%\'', result, 'Backslash and wildcard should each be escaped once');
	}

	@IsTest
	private static void shouldEscapeControlCharactersInStringValues() {
		String value = 'a\bb\fc\nd\re\tf';

		Test.startTest();
		String exact = Soql.EQUALS?.processStringValue(value);
		String contains = Soql.CONTAINS?.processStringValue(value);
		Test.stopTest();

		Assert.areEqual('\'a\\bb\\fc\\nd\\re\\tf\'', exact, 'Control characters should render as SOQL escapes');
		Assert.areEqual('\'%a\\bb\\fc\\nd\\re\\tf%\'', contains, 'Control characters should render as SOQL escapes');
	}

	@IsTest
	private static void shouldQuoteLikeValuesThatLookLikeOtherLiterals() {
		// LIKE compares text, so only a bind variable skips quoting, not what looks like an inner query or a date
		Soql.Condition parenthesized = new Soql.Condition(Account.Name, Soql.CONTAINS, '(50% off)');
		Soql.Condition dateLiteral = new Soql.Condition(Account.Name, Soql.STARTS_WITH, 'TODAY');
		Soql.Condition bound = new Soql.Condition(Account.Name, Soql.STARTS_WITH, ':pattern');

		Test.startTest();
		String parenthesizedOutput = parenthesized?.toString();
		String dateLiteralOutput = dateLiteral?.toString();
		String boundOutput = bound?.toString();
		Test.stopTest();

		Assert.areEqual('Name LIKE \'%(50\\% off)%\'', parenthesizedOutput, 'Parenthesized text was not quoted');
		Assert.areEqual('Name LIKE \'TODAY%\'', dateLiteralOutput, 'Date literal text was not quoted');
		Assert.areEqual('Name LIKE :pattern', boundOutput, 'Bind variable was quoted');
	}

	@IsTest
	private static void shouldOutputReferenceToParentFields() {
		// SOQL supports querying objects up to 5 relationships away from the FROM object
		Test.startTest();
		Soql.Selectable field1 = new Soql.ParentField(OpportunityContactRole.OpportunityId, Opportunity.AccountId);
		Soql.Selectable field2 = new Soql.ParentField(
			OpportunityContactRole.OpportunityId,
			Opportunity.AccountId,
			Account.OwnerId
		);
		Soql.Selectable field3 = new Soql.ParentField(
			OpportunityContactRole.OpportunityId,
			Opportunity.AccountId,
			Account.OwnerId,
			User.ProfileId
		);
		Soql.Selectable field4 = new Soql.ParentField(
			OpportunityContactRole.OpportunityId,
			Opportunity.AccountId,
			Account.OwnerId,
			User.ProfileId,
			Profile.UserLicenseId
		);
		Soql.Selectable field5 = new Soql.ParentField(
			OpportunityContactRole.OpportunityId,
			Opportunity.AccountId,
			Account.OwnerId,
			User.ProfileId,
			Profile.UserLicenseId,
			UserLicense.Name
		);
		Test.stopTest();

		Assert.areEqual('Opportunity.AccountId', field1?.toString(), 'Wrong ParentField value');
		Assert.areEqual('Opportunity.Account.OwnerId', field2?.toString(), 'Wrong ParentField value');
		Assert.areEqual('Opportunity.Account.Owner.ProfileId', field3?.toString(), 'Wrong ParentField value');
		Assert.areEqual(
			'Opportunity.Account.Owner.Profile.UserLicenseId',
			field4?.toString(),
			'Wrong ParentField value'
		);
		Assert.areEqual(
			'Opportunity.Account.Owner.Profile.UserLicense.Name',
			field5?.toString(),
			'Wrong ParentField value'
		);
	}

	@IsTest
	private static void shouldCreateAggregateClause() {
		Soql.Aggregation aggregation = new Soql.Aggregation(Soql.Function.COUNT, Account.Id);

		Test.startTest();
		String value = aggregation?.toString();
		Test.stopTest();

		Assert.areEqual('COUNT(Id)', value, 'Wrong toString() value');
	}

	@IsTest
	private static void shouldCreateAggregateClauseWithAlias() {
		Soql.Aggregation aggregation = new Soql.Aggregation(Soql.Function.COUNT, Account.Id);

		Test.startTest();
		String value = aggregation?.withAlias('num')?.toString();
		Test.stopTest();

		Assert.areEqual('COUNT(Id) num', value, 'Wrong toString() value');
	}

	@IsTest
	private static void shouldCreateAggregateClauseWithoutInnerField() {
		Soql.Aggregation aggregation = new Soql.Aggregation(Soql.Function.COUNT);

		Test.startTest();
		String value = aggregation?.toString();
		Test.stopTest();

		Assert.areEqual('COUNT()', value, 'Wrong toString() value');
	}

	@IsTest
	private static void shouldCreateBinderObject() {
		String key = 'ownerIds';
		List<Id> ownerIds = new List<Id>{ UserInfo.getUserId() };

		Test.startTest();
		Soql.Binder binder = new Soql.Binder(key, ownerIds);
		Test.stopTest();

		Assert.areEqual(key, binder?.getKey(), 'Wrong key');
		Assert.areEqual(':' + key, binder?.toString(), 'Wrong toString() value');
		Assert.isTrue(binder?.getValue() instanceof List<Id>, 'Wrong bind value type');
		List<Id> bindValues = (List<Id>) binder?.getValue();
		Assert.areEqual(1, bindValues?.size(), 'Wrong # of values');
	}

	@IsTest
	private static void shouldCreateEmptyBinder() {
		String key = 'ownerIds';

		Test.startTest();
		Soql.Binder binder = new Soql.Binder(key);
		Test.stopTest();

		Assert.areEqual(key, binder?.getKey(), 'Wrong key');
		Assert.areEqual(':' + key, binder?.toString(), 'Wrong toString() value');
		Assert.areEqual(null, binder?.getValue(), 'Wrong bind value');
	}

	@IsTest
	private static void shouldAddInnerQueryBindsToParent() {
		Soql.Binder owner = new Soql.Binder('ownerId', UserInfo.getUserId());
		Object innerQuery = new Soql.InnerQuery(Case.SObjectType)
			?.addSelect(Case.AccountId)
			?.addWhere(Case.OwnerId, Soql.EQUALS, owner)
			?.toInnerQuery();
		// Add the inner query to a Soql object, without explicitly adding the bind to the parent query:
		Soql testQuery = DatabaseLayer.Soql.newQuery(Account.SObjectType)
			?.addWhere(Account.Id, Soql.IN_COLLECTION, innerQuery)
			?.toSoql();
		String expected = 'SELECT Id FROM Account WHERE Id IN (SELECT AccountId FROM Case WHERE OwnerId = :ownerId)';

		Test.startTest();
		SoqlTest.validateQuery(testQuery, expected);
		Test.stopTest();

		String key = owner?.getKey();
		Boolean hasBind = testQuery?.binds?.containsKey(key);
		Assert.isTrue(hasBind, 'Did not add InnerQuery binds to Soql');
		Assert.areEqual(owner?.getValue(), testQuery?.binds?.get(key), 'Wrong `owner` bind value');
	}

	@IsTest
	private static void shouldAddSubqueryBindsToParent() {
		Soql.Binder owner = new Soql.Binder('ownerId', UserInfo.getUserId());
		Soql.Subquery subquery = new Soql.Subquery(Opportunity.AccountId)
			?.addWhere(Opportunity.OwnerId, Soql.EQUALS, owner)
			?.toSubquery();
		Soql testQuery = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(subquery)?.toSoql();
		String expected = 'SELECT Id, (SELECT Id FROM Opportunities WHERE OwnerId = :ownerId) FROM Account';

		Test.startTest();
		SoqlTest.validateQuery(testQuery, expected);
		Test.stopTest();

		String key = owner?.getKey();
		Boolean hasBind = testQuery?.binds?.containsKey(key);
		Assert.isTrue(hasBind, 'Did not add Subquery binds to Soql');
		Assert.areEqual(owner?.getValue(), testQuery?.binds?.get(key), 'Wrong `owner` bind value');
	}

	@IsTest
	private static void shouldAddNestedConditionalLogicBindsToWhereClause() {
		Id currentUserId = UserInfo.getUserId();
		Soql.Binder profileName = new Soql.Binder('profileName', 'System Administrator');
		Soql.Binder userId = new Soql.Binder('userId', currentUserId);
		Soql.ParentField profileNameField = new Soql.ParentField(User.ProfileId, Profile.Name);
		Soql.ConditionalLogic innerLogic = new Soql.ConditionalLogic()
			?.addCondition(User.Id, Soql.EQUALS, userId)
			?.addCondition(profileNameField, Soql.EQUALS, profileName);
		Soql.ConditionalLogic outerLogic = new Soql.ConditionalLogic()
			?.addCondition(User.IsActive, Soql.EQUALS, true)
			?.addCondition(innerLogic)
			?.setLogicType(Soql.LogicType.ANY_CONDITIONS);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.addWhere(outerLogic)?.toSoql();
		String expected = 'SELECT Id FROM User WHERE (IsActive = true OR (Id = :userId AND Profile.Name = :profileName))';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();

		Map<String, Object> expectedBinds = new Map<String, Object>{
			'profileName' => 'System Administrator',
			'userId' => currentUserId
		};
		Assert.areEqual(expectedBinds, soql?.binds, 'Did not add ConditionalLogic binds to Soql');
	}

	@IsTest
	private static void shouldAddConditionalLogicInnerQueryBindsToParent() {
		Id currentUserId = UserInfo.getUserId();
		Soql.Binder owner = new Soql.Binder('ownerId', currentUserId);
		Soql.ConditionalLogic innerLogic = new Soql.ConditionalLogic()?.addCondition(Case.OwnerId, Soql.EQUALS, owner);
		Soql.InnerQuery innerQuery = new Soql.InnerQuery(Case.SObjectType)
			?.addSelect(Case.AccountId)
			?.addWhere(innerLogic)
			?.toInnerQuery();
		Soql.ConditionalLogic outerLogic = new Soql.ConditionalLogic()
			?.addCondition(Account.Id, Soql.IN_COLLECTION, innerQuery);
		Soql testQuery = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addWhere(outerLogic)?.toSoql();
		String expected = 'SELECT Id FROM Account WHERE (Id IN (SELECT AccountId FROM Case WHERE (OwnerId = :ownerId)))';

		Test.startTest();
		SoqlTest.validateQuery(testQuery, expected);
		Test.stopTest();

		Map<String, Object> expectedBinds = new Map<String, Object>{ 'ownerId' => currentUserId };
		Assert.areEqual(expectedBinds, testQuery?.binds, 'Did not add InnerQuery binds to Soql');
	}

	@IsTest
	private static void shouldAddHavingBinds() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id);
		Soql.Binder minCount = new Soql.Binder('minCount', 0);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.ProfileId)
			?.addGroupBy(User.ProfileId)
			?.addHaving(count, Soql.GREATER_THAN, minCount)
			?.toSoql();
		String expected = 'SELECT ProfileId FROM User GROUP BY ProfileId HAVING COUNT(Id) > :minCount';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();

		Map<String, Object> expectedBinds = new Map<String, Object>{ 'minCount' => 0 };
		Assert.areEqual(expectedBinds, soql?.binds, 'Did not add HAVING binds to Soql');
	}

	@IsTest
	private static void shouldAddHavingCriteriaBinds() {
		String count = new Soql.Aggregation(Soql.Function.COUNT, User.Id)?.toString();
		Soql.Binder minCount = new Soql.Binder('minCount', 0);
		Soql.Binder maxCount = new Soql.Binder('maxCount', 100);
		Soql.ConditionalLogic havingLogic = new Soql.ConditionalLogic()
			?.addCondition(count, Soql.GREATER_THAN, minCount)
			?.addCondition(count, Soql.LESS_OR_EQUAL, maxCount);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addSelect(User.ProfileId)
			?.addGroupBy(User.ProfileId)
			?.setHavingCriteria(havingLogic)
			?.toSoql();
		String expected = 'SELECT ProfileId FROM User GROUP BY ProfileId HAVING COUNT(Id) > :minCount AND COUNT(Id) <= :maxCount';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();

		Map<String, Object> expectedBinds = new Map<String, Object>{ 'maxCount' => 100, 'minCount' => 0 };
		Assert.areEqual(expectedBinds, soql?.binds, 'Did not add HAVING criteria binds to Soql');
	}

	@IsTest
	private static void shouldAllowExplicitBindOfConditionalLogicBinder() {
		Id currentUserId = UserInfo.getUserId();
		Soql.Binder userId = new Soql.Binder('userId', currentUserId);
		Soql.ConditionalLogic logic = new Soql.ConditionalLogic()?.addCondition(User.Id, Soql.EQUALS, userId);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.addWhere(logic)?.addBind(userId)?.toSoql();
		String expected = 'SELECT Id FROM User WHERE (Id = :userId)';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();

		Map<String, Object> expectedBinds = new Map<String, Object>{ 'userId' => currentUserId };
		Assert.areEqual(expectedBinds, soql?.binds, 'Explicit addBind changed the registered binds');
	}

	@IsTest
	private static void shouldKeepExplicitBindForKeyOnlyBinder() {
		Id currentUserId = UserInfo.getUserId();
		Set<Id> userIds = new Set<Id>{ currentUserId };
		Soql.Binder placeholder = new Soql.Binder('userIds');
		Soql.ConditionalLogic logic = new Soql.ConditionalLogic()
			?.addCondition(User.Id, Soql.IN_COLLECTION, placeholder);
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)
			?.addBind('userIds', userIds)
			?.addWhere(logic)
			?.toSoql();
		String expected = 'SELECT Id FROM User WHERE (Id IN :userIds)';

		Test.startTest();
		SoqlTest.validateQuery(soql, expected);
		Test.stopTest();

		Map<String, Object> expectedBinds = new Map<String, Object>{ 'userIds' => userIds };
		Assert.areEqual(expectedBinds, soql?.binds, 'Key-only Binder overwrote the explicit bind');
	}

	@IsTest
	private static void shouldOrderByField() {
		Soql.SortOrder sortOrder = new Soql.SortOrder(Account.CreatedDate, Soql.SortDirection.ASCENDING);

		Test.startTest();
		String value = sortOrder?.toString();
		Test.stopTest();

		Assert.areEqual('CreatedDate ASC NULLS LAST', value, 'Wrong value');
	}

	@IsTest
	private static void shouldOrderByParentField() {
		Soql.ParentField field = new Soql.ParentField(Opportunity.AccountId, Account.CreatedDate);
		Soql.SortOrder sortOrder = new Soql.SortOrder(field, Soql.SortDirection.ASCENDING);

		Test.startTest();
		String value = sortOrder?.toString();
		Test.stopTest();

		Assert.areEqual('Account.CreatedDate ASC NULLS LAST', value, 'Wrong value');
	}

	@IsTest
	private static void shouldSpecifyNullOrder() {
		Soql.SortOrder sortOrder = new Soql.SortOrder(Account.CreatedDate, Soql.SortDirection.DESCENDING);

		Test.startTest();
		String value = sortOrder?.setNullOrder(Soql.NullOrder.NULLS_FIRST)?.toString();
		Test.stopTest();

		Assert.areEqual('CreatedDate DESC NULLS FIRST', value, 'Wrong value');
	}

	@IsTest
	private static void shouldApplyDirectionToEveryField() {
		List<SObjectField> fields = new List<SObjectField>{ Opportunity.Amount, Opportunity.CloseDate };
		Soql.SortOrder sortOrder = new Soql.SortOrder(fields, Soql.SortDirection.DESCENDING);

		Test.startTest();
		String value = sortOrder?.toString();
		Test.stopTest();

		Assert.areEqual('Amount DESC NULLS LAST, CloseDate DESC NULLS LAST', value, 'Wrong value');
	}

	@IsTest
	private static void shouldSetQueryIdentifier() {
		String identifier = 'My account query';
		Soql theQuery = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.toSoql();

		Test.startTest();
		theQuery?.setQueryIdentifier(identifier);
		Test.stopTest();

		Assert.areEqual(identifier, theQuery?.identifier, 'Wrong query identifier');
	}

	@IsTest
	private static void shouldCastToInnerQuery() {
		Soql.Builder builder = new Soql.InnerQuery(Case.SObjectType)?.addSelect(Case.AccountId);

		Test.startTest();
		Soql.InnerQuery result = builder?.toInnerQuery();
		Test.stopTest();

		Assert.areEqual(builder?.toString(), result?.toString(), 'Wrong query string');
	}

	@IsTest
	private static void shouldCastToSoql() {
		Soql.Builder builder = DatabaseLayer.Soql.newQuery(Case.SObjectType)?.addSelect(Case.AccountId);

		Test.startTest();
		Soql result = builder?.toSoql();
		Test.stopTest();

		Assert.areEqual(builder?.toString(), result?.toString(), 'Wrong query string');
	}

	@IsTest
	private static void shouldCastToSubquery() {
		Soql.Builder builder = new Soql.Subquery(Case.AccountId)?.addSelect(Case.Status);

		Test.startTest();
		Soql.Subquery result = builder?.toSubquery();
		Test.stopTest();

		Assert.areEqual(builder?.toString(), result?.toString(), 'Wrong query string');
	}

	@IsTest
	private static void shouldThrowExceptionIfInvalidCasting() {
		Soql.Builder builder = new Soql.Subquery(Case.AccountId)?.addSelect(Case.Status);

		Test.startTest();
		// Subquery is never an instance of Soql!
		try {
			builder?.toSoql();
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldRunPreAndPostProcessorPluginLogic() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());

		Test.startTest();
		DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.SoqlPluginSpy?.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(
			1,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numPostCalls,
			'Wrong number of post-soql plugin calls'
		);
	}

	@IsTest
	private static void shouldBlockAQueryPastTheQueryLimit() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();
		String expected = 'Too many SOQL queries: ' + (fake.queries + 1) + '\nQuery: [' + soql?.toString() + ']';
		Exception caught;

		Test.startTest();
		try {
			soql?.query();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
		Assert.areEqual(
			1,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
	}

	@IsTest
	private static void shouldQueryCustomMetadataPastTheQueryLimit() {
		// Custom metadata queries without long text fields spend no query
		Soql soql = DatabaseLayer.Soql.newQuery(DatabaseLayerParameter__mdt.SObjectType)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();

		Test.startTest();
		List<SObject> parameters = soql?.query();
		Test.stopTest();

		Assert.isNotNull(parameters, 'Did not query custom metadata');
	}

	@IsTest
	private static void shouldBlockSubqueriesPastTheAggregateQueryLimit() {
		Soql.Subquery contacts = new Soql.Subquery(Contact.AccountId);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(contacts)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.aggregateQueries = Limits.getLimitAggregateQueries();
		String expected = 'Too many aggregate queries: ' + (fake.aggregateQueries + 1);
		Exception caught;

		Test.startTest();
		try {
			soql?.query();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Boolean hasMessage = caught?.getMessage()?.startsWith(expected);
		Assert.isTrue(hasMessage, 'Wrong message: ' + caught?.getMessage());
	}

	@IsTest
	private static void shouldBlockNestedSubqueriesPastTheAggregateQueryLimit() {
		// A nested subquery spends an aggregate query too
		Soql.Subquery cases = new Soql.Subquery(Case.ContactId);
		Soql.Subquery contacts = new Soql.Subquery(Contact.AccountId)?.addSelect(cases)?.toSubquery();
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(contacts)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.aggregateQueries = Limits.getLimitAggregateQueries() - 1;
		String expected = 'Too many aggregate queries: ' + (fake.aggregateQueries + 2);
		Exception caught;

		Test.startTest();
		try {
			soql?.query();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Boolean hasMessage = caught?.getMessage()?.startsWith(expected);
		Assert.isTrue(hasMessage, 'Wrong message: ' + caught?.getMessage());
	}

	@IsTest
	private static void shouldNotCountASubquerySemiJoinAsAnAggregateQuery() {
		// A semi-join in a subquery's WHERE clause spends no aggregate query
		Soql.InnerQuery caseContactIds = new Soql.InnerQuery(Case.SObjectType)
			?.addSelect(Case.ContactId)
			?.toInnerQuery();
		Soql.Subquery contacts = new Soql.Subquery(Contact.AccountId)
			?.addWhere(Contact.Id, Soql.IN_COLLECTION, caseContactIds)
			?.toSubquery();
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(contacts)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.aggregateQueries = Limits.getLimitAggregateQueries() - 1;

		Test.startTest();
		List<Account> accounts = (List<Account>) soql?.query();
		Test.stopTest();

		Assert.isNotNull(accounts, 'Did not query');
	}

	@IsTest
	private static void shouldCountQueryWithSubqueriesPastTheAggregateQueryLimit() {
		// A COUNT() query drops the SELECT clause's subqueries
		Soql.Subquery contacts = new Soql.Subquery(Contact.AccountId);
		Soql soql = DatabaseLayer.Soql.newQuery(Account.SObjectType)?.addSelect(contacts)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.aggregateQueries = Limits.getLimitAggregateQueries();

		Test.startTest();
		Integer count = soql?.countQuery();
		Test.stopTest();

		Assert.isNotNull(count, 'Did not count');
	}

	@IsTest
	private static void shouldRestoreTheRowLimitWhenQueryFirstFails() {
		Soql soql = DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(200)?.toSoql();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();

		Test.startTest();
		try {
			soql?.queryFirst();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();

		Assert.areEqual(200, soql?.rowLimit, 'Did not restore the row limit');
	}

	@IsTest
	private static void shouldRunPluginErrorLogic() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());

		Test.startTest();
		try {
			// Can't query w/a null FROM object:
			DatabaseLayer.Soql.newQuery((SObjectType) null)?.toSoql()?.query();
			Assert.fail('Did not throw an Exception');
		} catch (Exception expected) {
			// As expected...
		}
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.SoqlPluginSpy?.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			1,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numPostCalls,
			'Wrong number of post-soql plugin calls'
		);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfInvalidApexClassDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins('an obviously invalid apex class name');

		Test.startTest();
		DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy?.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numPostCalls,
			'Wrong number of post-soql plugin calls'
		);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoValueDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(null);

		Test.startTest();
		DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy?.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numPostCalls,
			'Wrong number of post-soql plugin calls'
		);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoSettingsDefined() {
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
		DatabaseLayer.Plugins.init();

		Test.startTest();
		DatabaseLayer.Soql.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy?.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy?.numPostCalls,
			'Wrong number of post-soql plugin calls'
		);
	}

	@IsTest
	private static void shouldBuildTypeOfQuery() {
		Soql.TypeOf typeOfClause = new Soql.TypeOf(Task.WhatId)
			?.when(Account.SObjectType)
			?.thenSelect(Account.Name, Account.Phone)
			?.when(Opportunity.SObjectType)
			?.thenSelect(Opportunity.Name, Opportunity.StageName)
			?.elseSelect('Name');

		Test.startTest();
		String result = typeOfClause?.toString();
		Test.stopTest();

		String expected = 'TYPEOF What WHEN Account THEN Name, Phone WHEN Opportunity THEN Name, StageName ELSE Name END';
		Assert.areEqual(expected, result, 'TypeOf query not formatted correctly');
	}

	@IsTest
	private static void shouldBuildTypeOfQueryWithSObjectField() {
		Soql.TypeOf typeOfClause = new Soql.TypeOf(Task.WhatId)
			?.when(Account.SObjectType)
			?.thenSelect(Account.Name)
			?.elseSelect('Name');

		Test.startTest();
		String result = typeOfClause?.toString();
		Test.stopTest();

		String expected = 'TYPEOF What WHEN Account THEN Name ELSE Name END';
		Assert.areEqual(expected, result, 'TypeOf query with SObjectField not formatted correctly');
	}

	@IsTest
	private static void shouldBuildTypeOfQueryWithParentField() {
		Soql.Selectable parentField = new Soql.ParentField(Account.OwnerId, User.Name);
		Soql.TypeOf typeOfClause = new Soql.TypeOf(Task.WhatId)
			?.when(Account.SObjectType)
			?.thenSelect(parentField)
			?.elseSelect('Name');

		Test.startTest();
		String result = typeOfClause?.toString();
		Test.stopTest();

		String expected = 'TYPEOF What WHEN Account THEN Owner.Name ELSE Name END';
		Assert.areEqual(expected, result, 'TypeOf query with SObjectField not formatted correctly');
	}

	@IsTest
	private static void shouldBuildTypeOfQueryWithMultipleFields() {
		Soql.TypeOf typeOfClause = new Soql.TypeOf(Task.WhatId)
			?.when(Account.SObjectType)
			?.thenSelect(new List<SObjectField>{ Account.Name, Account.Phone, Account.Type })
			?.elseSelect('Name', 'Phone');

		Test.startTest();
		String result = typeOfClause?.toString();
		Test.stopTest();

		String expected = 'TYPEOF What WHEN Account THEN Name, Phone, Type ELSE Name, Phone END';
		Assert.areEqual(expected, result, 'TypeOf query with multiple fields not formatted correctly');
	}

	@IsTest
	private static void shouldBuildTypeOfQueryWithoutElse() {
		Soql.TypeOf typeOfClause = new Soql.TypeOf(Task.WhatId)
			?.when(Account.SObjectType)
			?.thenSelect(Account.Name)
			?.when(Opportunity.SObjectType)
			?.thenSelect(Opportunity.Name);

		Test.startTest();
		String result = typeOfClause?.toString();
		Test.stopTest();

		String expected = 'TYPEOF What WHEN Account THEN Name WHEN Opportunity THEN Name END';
		Assert.areEqual(expected, result, 'TypeOf query without ELSE not formatted correctly');
	}

	@IsTest
	private static void shouldUseTypeOfInSoqlQuery() {
		Soql.TypeOf typeOfClause = new Soql.TypeOf(Task.WhatId)
			?.when(Case.SObjectType)
			?.thenSelect(Case.CaseNumber)
			?.elseSelect('Name');
		Soql soql = DatabaseLayer.Soql.newQuery(Task.SObjectType)?.addSelect(typeOfClause)?.toSoql();

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		String expected = 'SELECT Id, TYPEOF What WHEN Case THEN CaseNumber ELSE Name END FROM Task';
		Assert.areEqual(expected, result, 'SOQL query with TypeOf not formatted correctly');
	}

	@IsTest
	private static void shouldBuildTypeOfWithStringConstructor() {
		Soql.TypeOf typeOfClause = new Soql.TypeOf('What')?.when(Account.SObjectType)?.thenSelect(Account.Name);

		Test.startTest();
		String result = typeOfClause?.toString();
		Test.stopTest();

		String expected = 'TYPEOF What WHEN Account THEN Name END';
		Assert.areEqual(expected, result, 'TypeOf with string constructor not formatted correctly');
	}

	@IsTest
	private static void shouldBuildTypeOfWithParentField() {
		Soql.ParentField parentField = new Soql.ParentField(Case.ContactId, Contact.OwnerId);
		Soql.TypeOf typeOfClause = new Soql.TypeOf(parentField)?.when(User.SObjectType)?.thenSelect(User.Name);

		Test.startTest();
		String result = typeOfClause?.toString();
		Test.stopTest();

		String expected = 'TYPEOF Contact.Owner WHEN User THEN Name END';
		Assert.areEqual(expected, result, 'TypeOf with parent field not formatted correctly');
	}

	@IsTest
	private static void shouldTestAllThenSelectOverloads() {
		Soql.TypeOf typeOfClause = new Soql.TypeOf(Task.WhatId);

		Test.startTest();
		typeOfClause?.when(Account.SObjectType)?.thenSelect(Account.Name);
		typeOfClause?.when(Contact.SObjectType)?.thenSelect(Contact.FirstName, Contact.LastName);
		typeOfClause?.when(Lead.SObjectType)?.thenSelect(Lead.FirstName, Lead.LastName, Lead.Company);
		typeOfClause
			?.when(Opportunity.SObjectType)
			?.thenSelect(Opportunity.Name, Opportunity.StageName, Opportunity.Amount, Opportunity.CloseDate);
		typeOfClause
			?.when(Case.SObjectType)
			?.thenSelect(Case.Subject, Case.Status, Case.Priority, Case.Origin, Case.Type);
		String result = typeOfClause?.toString();
		Test.stopTest();

		Boolean hasAccount = result?.contains('WHEN Account THEN Name');
		Boolean hasContact = result?.contains('WHEN Contact THEN FirstName, LastName');
		Boolean hasLead = result?.contains('WHEN Lead THEN FirstName, LastName, Company');
		Boolean hasOpportunity = result?.contains('WHEN Opportunity THEN Name, StageName, Amount, CloseDate');
		Boolean hasCase = result?.contains('WHEN Case THEN Subject, Status, Priority, Origin, Type');
		Assert.isTrue(hasAccount, 'Missing Account WHEN clause');
		Assert.isTrue(hasContact, 'Missing Contact WHEN clause');
		Assert.isTrue(hasLead, 'Missing Lead WHEN clause');
		Assert.isTrue(hasOpportunity, 'Missing Opportunity WHEN clause');
		Assert.isTrue(hasCase, 'Missing Case WHEN clause');
	}

	@IsTest
	private static void shouldTestAllElseSelectOverloads() {
		List<String> fields = new List<String>{ 'Name', 'Description' };

		Test.startTest();
		String oneField = new Soql.TypeOf(Task.WhatId)?.elseSelect('Name')?.toString();
		String twoFields = new Soql.TypeOf(Task.WhatId)?.elseSelect('Name', 'Type')?.toString();
		String threeFields = new Soql.TypeOf(Task.WhatId)?.elseSelect('Name', 'Type', 'Status')?.toString();
		String fourFields = new Soql.TypeOf(Task.WhatId)?.elseSelect('Name', 'Type', 'Status', 'Id')?.toString();
		String fiveFields = new Soql.TypeOf(Task.WhatId)
			?.elseSelect('Name', 'Type', 'Status', 'Id', 'CreatedDate')
			?.toString();
		String listFields = new Soql.TypeOf(Task.WhatId)?.elseSelect(fields)?.toString();
		Test.stopTest();

		Boolean hasOneField = oneField?.contains('ELSE Name');
		Boolean hasTwoFields = twoFields?.contains('ELSE Name, Type');
		Boolean hasThreeFields = threeFields?.contains('ELSE Name, Type, Status');
		Boolean hasFourFields = fourFields?.contains('ELSE Name, Type, Status, Id');
		Boolean hasFiveFields = fiveFields?.contains('ELSE Name, Type, Status, Id, CreatedDate');
		Boolean hasListFields = listFields?.contains('ELSE Name, Description');
		Assert.isTrue(hasOneField, 'Missing single field ELSE');
		Assert.isTrue(hasTwoFields, 'Missing 2 field ELSE');
		Assert.isTrue(hasThreeFields, 'Missing 3 field ELSE');
		Assert.isTrue(hasFourFields, 'Missing 4 field ELSE');
		Assert.isTrue(hasFiveFields, 'Missing 5 field ELSE');
		Assert.isTrue(hasListFields, 'Missing List<String> ELSE');
	}

	@IsTest
	private static void shouldHandleNullFieldsInOverloads() {
		Test.startTest();
		String thenResult = new Soql.TypeOf(Task.WhatId)
			?.when(Account.SObjectType)
			?.thenSelect(Account.Name, Account.Type, null, null, null)
			?.toString();
		String elseResult = new Soql.TypeOf(Task.WhatId)?.elseSelect('Name', 'Type', null, null, null)?.toString();
		Test.stopTest();

		Boolean hasThenFields = thenResult?.contains('WHEN Account THEN Name, Type');
		Boolean hasElseFields = elseResult?.contains('ELSE Name, Type');
		Assert.isTrue(hasThenFields, 'Should handle null fields in thenSelect');
		Assert.isTrue(hasElseFields, 'Should handle null fields in elseSelect');
	}

	// **** HELPER **** //
	/**
	 * @description Renders a `Name = <value>` condition for each value
	 * @param values The condition values
	 * @return The rendered conditions, in order
	 */
	private static List<String> renderNameConditions(List<String> values) {
		List<String> results = new List<String>{};
		for (String value : values) {
			Soql.Condition condition = new Soql.Condition(Account.Name, Soql.EQUALS, value);
			results?.add(condition?.toString());
		}
		return results;
	}

	/**
	 * @description Filters Opportunities on CloseDate by a date value, then checks the SOQL and runs it
	 * A fiscal literal is only checked: an org with custom fiscal years errors on one outside the years it defines
	 * @param value The date value, ex: a Soql.DateLiteral
	 * @param literal The date literal the value should render as
	 */
	private static void validateCloseDate(Object value, String literal) {
		Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
			?.addWhere(Opportunity.CloseDate, Soql.EQUALS, value)
			?.toSoql();
		String expected = 'SELECT Id FROM Opportunity WHERE CloseDate = ' + literal;
		if (literal?.contains('FISCAL') == true) {
			String actual = soql?.toString();
			Assert.areEqual(expected, actual, 'Unexpected SOQL output');
		} else {
			SoqlTest.validateQuery(soql, expected);
		}
	}

	/**
	 * @description Builds a relative date, and returns what it throws
	 * @param count The number of units
	 * @param unit The unit
	 * @return The exception, or null when none was thrown
	 */
	private static Exception catchRelativeDate(Integer count, Soql.DateUnit unit) {
		Exception caught;
		try {
			Soql.RelativeDate.last(count, unit);
		} catch (Exception error) {
			caught = error;
		}
		return caught;
	}

	/**
	 * @description Calls selectAll with a lookup field, or with a relationship path when the field is null
	 * @param builder The query to call it on
	 * @param field The lookup field, or null
	 * @param path The relationship path
	 * @return The exception, or null when none was thrown
	 */
	private static Exception catchSelectAll(Soql.Builder builder, SObjectField field, String path) {
		Exception caught;
		try {
			if (field != null) {
				builder?.selectAll(field);
			} else {
				builder?.selectAll(path);
			}
		} catch (Exception error) {
			caught = error;
		}
		return caught;
	}

	/**
	 * @description Counts fields directly on a relationship, not on its own parents
	 * Counts `Contact.Name` but not `Contact.Account.Name` for the prefix `Contact.`
	 * @param clauses The SELECT clauses
	 * @param prefix The relationship, ex: `Contact.`
	 * @return The number of fields directly on the relationship
	 */
	private static Integer countFieldsUnder(Set<String> clauses, String prefix) {
		Integer count = 0;
		for (String clause : clauses ?? new Set<String>{}) {
			String rest = clause?.removeStart(prefix);
			Boolean isDirect = clause?.startsWith(prefix) == true && rest?.contains('.') == false;
			count += isDirect ? 1 : 0;
		}
		return count;
	}

	/**
	 * @description Inserts a Chatter Free user, which has no access to Account, so every Account field is inaccessible
	 * @return The user
	 */
	private static User buildRestrictedUser() {
		return DatabaseLayerTestUtils.insertUser('Chatter Free User');
	}

	/**
	 * @description Inserts a user who can read Contacts, Accounts, and Account.Industry, but not Contact.AccountId
	 * Minimum Access grants nothing, so the permission set's access is all the user has
	 * @return The user
	 */
	private static User buildUserWithoutAccountLookup() {
		User restrictedUser = DatabaseLayerTestUtils.insertUser('Minimum Access - Salesforce');
		PermissionSet access = new PermissionSet(Label = 'Accounts and Contacts', Name = 'AccountsAndContacts');
		insert access;
		List<SObject> permissions = new List<SObject>{
			new ObjectPermissions(ParentId = access?.Id, SobjectType = 'Account', PermissionsRead = true),
			new ObjectPermissions(ParentId = access?.Id, SobjectType = 'Contact', PermissionsRead = true),
			new FieldPermissions(
				ParentId = access?.Id,
				SobjectType = 'Account',
				Field = 'Account.Industry',
				PermissionsRead = true
			),
			new PermissionSetAssignment(AssigneeId = restrictedUser?.Id, PermissionSetId = access?.Id)
		};
		insert permissions;
		return restrictedUser;
	}

	/**
	 * @description Checks the query's SOQL, then runs it, so the platform confirms the SOQL is valid
	 * @param soql The query
	 * @param expected The SOQL it should render
	 * @return The query's results
	 */
	private static Object validateQuery(Soql soql, String expected) {
		Assert.areEqual('"' + expected + '"', '"' + soql + '"', 'Unexpected SOQL output');
		// This test will always run the queries in system mode to prevent FLS/CRUD errors
		// when the test is run by non-admin users (ex., CICD integrations w/minimal object access)
		soql?.setAccessLevel(System.AccessLevel.SYSTEM_MODE);
		return soql?.query();
	}

	/**
	 * @description A subclass that assigns its SELECT clauses
	 * Subscriber subclasses could assign them before selectClauses expanded selectAll requests on each read
	 */
	private class AssigningSoql extends Soql {
		/** @description Assigns the clauses, replacing any selection, including selectAll requests made before */
		private AssigningSoql() {
			super();
			this.setFrom(Account.SObjectType);
			this.selectAll();
			this.selectClauses = new Set<String>{ 'Id', 'Name' };
		}
	}

	/** @description An aggregate query's row, which query(Type) deserializes results into */
	private class SampleWrapper {
		/** @description The `numRecords` alias */
		public Integer numRecords;
		/** @description The `profileName` alias */
		public String profileName;
	}
}
