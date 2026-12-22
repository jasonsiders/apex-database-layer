/** @description Runs `InvocableSoql` with sharing, as Flow does, with no Apex caller whose sharing it could inherit */
@IsTest
private with sharing class InvocableSoqlTest {
	/** @description Values for a query without conditions, which binds none */
	private static final List<Object> NO_VALUES = new List<Object>{};
	/** @description Titles a user might type, ex: text1 = {!$Record.Title} */
	private static final List<String> TITLES = new List<String>{
		'acme corp',
		'ACME Corp',
		'Acme Corporation',
		'café noir',
		'O\'Brien & Sons',
		'50% Off_Co',
		'50% off_co',
		'Back\\slash Ltd',
		'No Match Inc',
		null,
		'Zeta',
		'zeta',
		'Acme',
		'Ac%',
		'50%',
		'50_',
		'Back\\',
		'Caf',
		'o\''
	};

	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
		DatabaseLayer.useMockSoql();
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldQueryWithStaticCondition() {
		Account acme = InvocableSoqlTest.initAccount('Acme', null);
		InvocableSoqlTest.mockRows(new List<SObject>{ acme });
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')?.addField('Name');
		query?.addCondition('Name', 'EQUALS', 'Acme');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		Assert.areEqual(1, output?.records?.size(), 'Wrong # of records');
		Assert.areEqual(acme, output?.record, 'Wrong record');
		Assert.areEqual('SELECT Id, Name FROM Account WHERE Name = \'Acme\'', output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldMatchNullForABlankValue() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		// A real query, since only the database shows a null bind matches records with no value, like Get Records
		DatabaseLayer.useRealSoql();
		Account account = new Account(Name = 'Acme');
		// From API 67.0 DML and SOQL default to user mode, so system mode keeps the running user's FLS out of it:
		insert as system account;
		Contact orphan = new Contact(LastName = 'Orphan');
		Contact employee = new Contact(LastName = 'Employee', AccountId = account.Id);
		insert as system new List<Contact>{ orphan, employee };
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact');
		query?.addCondition('AccountId', 'EQUALS', null);
		InvocableSoql.Input input = query?.toInput();
		input.accessLevel = 'SYSTEM_MODE';

		Test.startTest();
		InvocableSoql.Output output = InvocableSoqlTest.invoke(input);
		Test.stopTest();

		Assert.areEqual(1, output?.records?.size(), 'Wrong # of records');
		Assert.areEqual(orphan.Id, output?.record?.Id, 'Wrong record');
		Assert.areEqual('SELECT Id, AccountId FROM Contact WHERE AccountId = null', output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldReturnEmptyResults() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		Assert.isTrue(output?.records?.isEmpty(), 'Wrong records: ' + output?.records);
		Assert.isNull(output?.record, 'Wrong single record');
		Assert.areEqual('SELECT Id FROM Account', output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldBindSlotValues() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		// One real query, since only the database rejects a bind of the wrong type, ex: a Decimal for an Integer field
		DatabaseLayer.useRealSoql();
		Account account = new Account(Name = 'Acme', NumberOfEmployees = 50);
		insert as system account;
		Date birthdate = Date.newInstance(2000, 1, 15);
		List<Contact> contacts = new List<Contact>{
			new Contact(AccountId = account.Id, Birthdate = birthdate, LastName = 'Match'),
			new Contact(AccountId = account.Id, Birthdate = birthdate, LastName = 'Other')
		};
		insert as system contacts;
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('LastName');
		query?.addSlotCondition('LastName', 'EQUALS', 'text1');
		query?.addSlotCondition('Birthdate', 'EQUALS', 'date1');
		query?.addSlotCondition('IsDeleted', 'EQUALS', 'boolean1');
		// Flow passes numbers as Decimals, which SOQL can't bind to an Integer field without coercion:
		query?.addSlotCondition('Account.NumberOfEmployees', 'EQUALS', 'number1');
		query?.addSlotCondition('LastModifiedDate', 'GREATER_THAN', 'dateTime1');
		InvocableSoql.Input input = query?.toInput();
		input.text1 = 'Match';
		input.date1 = birthdate;
		input.boolean1 = false;
		input.number1 = 50.0;
		input.dateTime1 = DateTime.newInstanceGmt(2000, 1, 1, 12, 30, 0);
		input.accessLevel = 'SYSTEM_MODE';
		// Differing only in its number, this interview merges with the first, so the query binds a list of them:
		String inputJson = JSON.serialize(input);
		InvocableSoql.Input otherInput = (InvocableSoql.Input) JSON.deserialize(inputJson, InvocableSoql.Input.class);
		otherInput.number1 = 60.0;
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ input, otherInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Integer numQueries = Limits.getQueries();
		Test.stopTest();

		InvocableSoql.Output output = outputs?.get(0);
		Assert.areEqual(1, numQueries, 'Did not merge the interviews');
		Assert.areEqual(1, output?.records?.size(), 'Wrong # of records');
		Assert.isTrue(outputs?.get(1)?.records?.isEmpty(), 'Wrong records for the other number');
		String expected =
			'SELECT Id, LastName, Birthdate, IsDeleted, Account.NumberOfEmployees, LastModifiedDate FROM Contact ' +
			'WHERE LastName = \'Match\' AND Birthdate = 2000-01-15 AND IsDeleted = false AND ' +
			'Account.NumberOfEmployees = 50 AND LastModifiedDate > 2000-01-01T12:30:00Z';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldBindTimes() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('BusinessHours');
		query?.addSlotCondition('MondayStartTime', 'GREATER_OR_EQUAL', 'time1');
		// A typed time has no zone; JSON alone would read it in the running user's time zone:
		query?.addCondition('MondayEndTime', 'LESS_THAN', '17:30');
		InvocableSoql.Input input = query?.toInput();
		input.time1 = Time.newInstance(9, 30, 0, 0);

		Test.startTest();
		InvocableSoql.Output output = InvocableSoqlTest.invoke(input);
		Test.stopTest();

		String expected =
			'SELECT Id, MondayStartTime, MondayEndTime FROM BusinessHours ' +
			'WHERE MondayStartTime >= 09:30:00.000Z AND MondayEndTime < 17:30:00.000Z';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldBindBlankDatesAsNull() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact');
		query?.addSlotCondition('Birthdate', 'EQUALS', 'date1');
		query?.addSlotCondition('EmailBouncedDate', 'EQUALS', 'dateTime1');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		// Like Get Records, a blank resource finds blank fields; JSON alone can't read null as a date:
		Map<String, Object> binds = spy.queries?.get(0)?.binds;
		Boolean isDateBound = binds?.containsKey('bind0');
		Assert.isTrue(isDateBound, 'Did not bind the date: ' + binds);
		Assert.isNull(binds?.get('bind0'), 'Wrong date bind: ' + binds);
		InvocableSoqlTest.assertEndsWith(output?.queryString, 'Birthdate = null AND EmailBouncedDate = null');
	}

	@IsTest
	private static void shouldBindBlankTimesAsNull() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('BusinessHours');
		query?.addSlotCondition('MondayStartTime', 'EQUALS', 'time1');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		String expected = 'SELECT Id, MondayStartTime FROM BusinessHours WHERE MondayStartTime = null';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldMatchRecordCollectionByIds() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		Account account = InvocableSoqlTest.initAccount('Acme', null);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('LastName');
		query?.addSlotCondition('AccountId', 'IN', 'recordCollection1');
		InvocableSoql.Input input = query?.toInput();
		// Duplicates collapse, like they would in IN:
		input.recordCollection1 = new List<Account>{ account, account };

		Test.startTest();
		InvocableSoql.Output output = InvocableSoqlTest.invoke(input);
		Test.stopTest();

		Object boundIds = spy.queries?.get(0)?.binds?.get('bind0');
		Assert.areEqual(new List<Id>{ account.Id }, boundIds, 'Wrong bound IDs');
		InvocableSoqlTest.assertEndsWith(output?.queryString, 'WHERE AccountId IN (\'' + account.Id + '\')');
	}

	@IsTest
	private static void shouldThrowForRecordWithoutId() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact');
		query?.addSlotCondition('AccountId', 'IN', 'recordCollection1');
		InvocableSoql.Input input = query?.toInput();
		input.recordCollection1 = new List<Account>{ new Account(Name = 'Unsaved') };

		Test.startTest();
		Exception caughtError = InvocableSoqlTest.captureError(input);
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, IllegalArgumentException.class, 'Wrong error: ' + caughtError);
	}

	@IsTest
	private static void shouldBindUnsetCollectionAsEmpty() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addSlotCondition('Name', 'IN', 'textCollection1');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		Assert.areEqual('SELECT Id, Name FROM Account WHERE Name IN ()', output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldEscapeWildcardsForContains() {
		Test.startTest();
		InvocableSoql.Output output = InvocableSoqlTest.invokeOnName('CONTAINS', '50%');
		Test.stopTest();

		String expected = 'SELECT Id, Name FROM Account WHERE Name LIKE \'%50\\%%\'';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldEscapeWildcardsForStartsWith() {
		Test.startTest();
		InvocableSoql.Output output = InvocableSoqlTest.invokeOnName('STARTS_WITH', 'a_');
		Test.stopTest();

		String expected = 'SELECT Id, Name FROM Account WHERE Name LIKE \'a\\_%\'';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldQueryEndsWithAsALeadingWildcard() {
		Test.startTest();
		InvocableSoql.Output output = InvocableSoqlTest.invokeOnName('ENDS_WITH', 'now');
		Test.stopTest();

		String expected = 'SELECT Id, Name FROM Account WHERE Name LIKE \'%now\'';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldPassLikePatternsThrough() {
		Test.startTest();
		InvocableSoql.Output output = InvocableSoqlTest.invokeOnName('LIKE', 'a_b');
		Test.stopTest();

		// LIKE passes its pattern through, wildcards and all:
		String expected = 'SELECT Id, Name FROM Account WHERE Name LIKE \'a_b\'';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldQueryParentFields() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('Account.Name');
		query?.addCondition('Account.Owner.IsActive', 'EQUALS', 'true');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		String expected = 'SELECT Id, Account.Name, Account.Owner.IsActive FROM Contact WHERE Account.Owner.IsActive = true';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldQueryPolymorphicParentFields() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Task')?.addField('Who.Name');
		query?.addCondition('Who.Type', 'EQUALS', 'Contact');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		String expected = 'SELECT Id, Who.Name, Who.Type FROM Task WHERE Who.Type = \'Contact\'';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldApplyCustomConditionLogic() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('Name', 'EQUALS', 'Acme');
		query?.addCondition('Name', 'EQUALS', 'Beta');
		query?.addCondition('Site', 'EQUALS', 'West');
		query?.setConditionLogic('1 OR (2 AND NOT 3)');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		// Grouped, so a condition that a SOQL plugin adds applies to all of it:
		String expected =
			'SELECT Id, Name, Site FROM Account ' +
			'WHERE (Name = \'Acme\' OR (Name = \'Beta\' AND (NOT Site = \'West\')))';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldApplyAnyConditionLogic() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('Name', 'EQUALS', 'Acme');
		query?.addCondition('Name', 'EQUALS', 'Beta');
		query?.addCondition('Site', 'EQUALS', 'West');
		query?.setConditionLogic('or');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		Boolean isEitherCondition = output?.queryString?.contains('Name = \'Acme\' OR Name = \'Beta\' OR Site');
		Assert.isTrue(isEitherCondition, 'Wrong query: ' + output?.queryString);
	}

	@IsTest
	private static void shouldWrapNegatedGroups() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('Name', 'EQUALS', 'Acme');
		query?.addCondition('Name', 'EQUALS', 'Beta');
		query?.addCondition('Site', 'EQUALS', 'East');
		query?.setConditionLogic('not (1 or 2) and not not 3');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		String expected =
			'SELECT Id, Name, Site FROM Account WHERE (NOT (Name = \'Acme\' OR Name = \'Beta\')) AND ' +
			'(NOT (NOT Site = \'East\'))';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldRejectInvalidConditionLogic() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('Name', 'EQUALS', 'Acme');
		// SOQL would fail every query on a syntax error, so the action fails first, naming the logic
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.copy()?.setConditionLogic('1 OR Name != null')?.toInput(),
			query?.copy()?.setConditionLogic('1 AND 2')?.toInput(),
			query?.copy()?.setConditionLogic('NOT (1')?.toInput(),
			query?.copy()?.setConditionLogic('(1 OR 1) AND 1 OR 1')?.toInput()
		};

		Test.startTest();
		List<Exception> errors = InvocableSoqlTest.captureErrors(inputs);
		Test.stopTest();

		Integer numRejected = InvocableSoqlTest.countRejected(errors);
		Assert.areEqual(inputs?.size(), numRejected, 'Accepted invalid condition logic: ' + errors);
	}

	@IsTest
	private static void shouldRejectLogicThatLeavesOutACondition() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('Name', 'EQUALS', 'Acme');
		query?.addCondition('Site', 'EQUALS', 'East');
		// Like Get Records, a condition the logic leaves out fails, rather than silently not applying
		query?.setConditionLogic('1');

		Test.startTest();
		Exception caughtError = query?.captureError();
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, IllegalArgumentException.class, 'Wrong error: ' + caughtError);
	}

	@IsTest
	private static void shouldRejectLogicWithALongDigitRunCleanly() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('Name', 'EQUALS', 'Acme');
		// A backtracking regex would hit Apex's "Regex too complicated" limit, which no catch block can handle
		String digits = '1'.repeat(40);
		query?.setConditionLogic(digits + 'x');

		Test.startTest();
		Exception caughtError = query?.captureError();
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, IllegalArgumentException.class, 'Wrong error: ' + caughtError);
	}

	@IsTest
	private static void shouldReadSlotsAgainWhenAnInputIsReused() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		InvocableSoql.Input input = query?.toTextInput('Acme');
		InvocableSoql.Output firstOutput = InvocableSoqlTest.invoke(input);
		input.text1 = 'Beta';

		Test.startTest();
		InvocableSoql.Output secondOutput = InvocableSoqlTest.invoke(input);
		Test.stopTest();

		Assert.areEqual(
			'SELECT Id, Name FROM Account WHERE Name = \'Acme\'',
			firstOutput?.queryString,
			'Wrong 1st query'
		);
		Assert.areEqual(
			'SELECT Id, Name FROM Account WHERE Name = \'Beta\'',
			secondOutput?.queryString,
			'Read a stale slot'
		);
	}

	@IsTest
	private static void shouldRenderLiteralOnlyConditions() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addValuesCondition('Name', 'INCLUDES', new List<String>{ 'a;b', 'c' });
		query?.addValuesCondition('Site', 'EXCLUDES', new List<String>{ 'it\'s', 'C:\\' });
		query?.addCondition('Phone', 'IS_NULL', 'true');
		// Like Get Records, Is Null takes true or false; false finds the records with a value
		query?.addCondition('Fax', 'IS_NULL', 'false');
		query?.addDateLiteralCondition('CreatedDate', 'GREATER_THAN', 'LAST_N_DAYS:30');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		String expected =
			'SELECT Id, Name, Site, Phone, Fax, CreatedDate FROM Account WHERE Name INCLUDES (\'a;b\', \'c\') AND ' +
			'Site EXCLUDES (\'it\\\'s\', \'C:\\\\\') AND Phone = null AND Fax != null AND CreatedDate > LAST_N_DAYS:30';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldRejectMalformedDateLiteral() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addDateLiteralCondition('CreatedDate', 'EQUALS', 'TODAY OR Name != null');

		Test.startTest();
		Exception caughtError = query?.captureError();
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, IllegalArgumentException.class, 'Wrong error: ' + caughtError);
	}

	@IsTest
	private static void shouldApplyOrderByLimitAndOffset() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')?.addField('Name');
		query?.addOrderBy('Name', 'DESCENDING', 'NULLS_LAST');
		// A blank null order is SOQL's default, NULLS FIRST, so the query sorts like Get Records
		query?.addOrderBy('Id', null, null);
		query?.setRowLimit(1);
		query?.setRowOffset(1);

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		String expected = 'SELECT Id, Name FROM Account ORDER BY Name DESC NULLS LAST, Id ASC NULLS FIRST LIMIT 1 OFFSET 1';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldRejectLimitsAndOffsetsSoqlWould() {
		// A merged query leaves out LIMIT and OFFSET, so SOQL never checks them; the action must, at any batch size
		InvocableSoqlTest.QueryBuilder negativeLimit = new InvocableSoqlTest.QueryBuilder('Account');
		negativeLimit?.setRowLimit(-1);
		InvocableSoqlTest.QueryBuilder negativeOffset = new InvocableSoqlTest.QueryBuilder('Account');
		negativeOffset?.setRowOffset(-1);
		InvocableSoqlTest.QueryBuilder largeOffset = new InvocableSoqlTest.QueryBuilder('Account');
		largeOffset?.setRowOffset(2001);
		InvocableSoqlTest.QueryBuilder lockedOffset = new InvocableSoqlTest.QueryBuilder('Account');
		lockedOffset?.setRowOffset(0);
		lockedOffset?.setUsage('FOR_UPDATE');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			negativeLimit?.toInput(),
			negativeOffset?.toInput(),
			largeOffset?.toInput(),
			lockedOffset?.toInput()
		};

		Test.startTest();
		List<Exception> errors = InvocableSoqlTest.captureErrors(inputs);
		Test.stopTest();

		Integer numRejected = InvocableSoqlTest.countRejected(errors);
		Assert.areEqual(inputs?.size(), numRejected, 'Accepted a limit or offset SOQL rejects: ' + errors);
	}

	@IsTest
	private static void shouldAcceptTheLimitsAndOffsetsSoqlAllows() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.setRowLimit(0);
		query?.setRowOffset(2000);

		Test.startTest();
		Exception caughtError = query?.captureError();
		Test.stopTest();

		Assert.isNull(caughtError, 'Rejected a limit of 0 or an offset of 2,000: ' + caughtError);
	}

	@IsTest
	private static void shouldApplyUsage() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('IsDeleted', 'EQUALS', 'true');
		query?.setUsage('ALL_ROWS');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		String expected = 'SELECT Id, IsDeleted FROM Account WHERE IsDeleted = true ALL ROWS';
		Assert.areEqual(expected, output?.queryString, 'Wrong query');
	}

	@IsTest
	private static void shouldApplySystemMode() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoql.Input input = new InvocableSoqlTest.QueryBuilder('Account')?.toInput();
		input.accessLevel = 'SYSTEM_MODE';

		Test.startTest();
		InvocableSoqlTest.invoke(input);
		Test.stopTest();

		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, spy.queries?.get(0)?.accessLevel, 'Wrong access level');
	}

	@IsTest
	private static void shouldDefaultToUserMode() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoql.Input input = new InvocableSoqlTest.QueryBuilder('Account')?.toInput();

		Test.startTest();
		InvocableSoqlTest.invoke(input);
		Test.stopTest();

		Assert.areEqual(System.AccessLevel.USER_MODE, spy.queries?.get(0)?.accessLevel, 'Did not default to USER_MODE');
	}

	@IsTest
	private static void shouldRejectAnUnknownAccessLevel() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		InvocableSoql.Input input = new InvocableSoqlTest.QueryBuilder('Account')?.toInput();
		input.accessLevel = 'GOD_MODE';

		Test.startTest();
		Exception caughtError = InvocableSoqlTest.captureError(input);
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, IllegalArgumentException.class, 'Wrong error: ' + caughtError);
	}

	@IsTest
	private static void shouldRejectSystemModeWithoutTheOptIn() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoql.Input input = new InvocableSoqlTest.QueryBuilder('Account')?.toInput();
		input.accessLevel = 'SYSTEM_MODE';

		Test.startTest();
		Exception caughtError = InvocableSoqlTest.captureError(input);
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, IllegalArgumentException.class, 'Wrong error: ' + caughtError);
		Assert.isTrue(spy.queries?.isEmpty(), 'Queried despite the error');
	}

	@IsTest
	private static void shouldApplySharingInSystemModeByDefault() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		// Activities are private by default, so another user can't see this task unless sharing is ignored
		DatabaseLayer.useRealSoql();
		Task hidden = new Task(Subject = 'Hidden');
		insert hidden;
		User viewer = DatabaseLayerTestUtils.insertUser('Standard User');
		List<InvocableSoql.Input> inputs = InvocableSoqlTest.initHiddenTaskInputs();

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoqlTest.invokeAs(viewer, inputs);
		Test.stopTest();

		Assert.areEqual(0, outputs?.get(0)?.records?.size(), 'SYSTEM_MODE ignored sharing without the parameter');
		Assert.areEqual(0, outputs?.get(1)?.records?.size(), 'USER_MODE ignored sharing');
	}

	@IsTest
	private static void shouldIgnoreSharingInSystemModeWhenConfigured() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemModeWithoutSharing', 'true');
		DatabaseLayer.Plugins.init();
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		// Activities are private by default, so another user can't see this task unless sharing is ignored
		DatabaseLayer.useRealSoql();
		Task hidden = new Task(Subject = 'Hidden');
		insert hidden;
		User viewer = DatabaseLayerTestUtils.insertUser('Standard User');
		List<InvocableSoql.Input> inputs = InvocableSoqlTest.initHiddenTaskInputs();

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoqlTest.invokeAs(viewer, inputs);
		Test.stopTest();

		Assert.areEqual(1, outputs?.get(0)?.records?.size(), 'SYSTEM_MODE applied sharing');
		Assert.areEqual(0, outputs?.get(1)?.records?.size(), 'USER_MODE ignored sharing');
	}

	@IsTest
	private static void shouldTellTheEditorSystemModeAppliesSharingByDefault() {
		Test.startTest();
		Boolean isWithoutSharing = InvocableSoql.isSystemModeWithoutSharing();
		Test.stopTest();

		Assert.isFalse(isWithoutSharing, 'SYSTEM_MODE ignored sharing without the parameter');
	}

	@IsTest
	private static void shouldTellTheEditorWhenSystemModeIgnoresSharing() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemModeWithoutSharing', 'true');
		DatabaseLayer.Plugins.init();

		Test.startTest();
		Boolean isWithoutSharing = InvocableSoql.isSystemModeWithoutSharing();
		Test.stopTest();

		Assert.isTrue(isWithoutSharing, 'SYSTEM_MODE applied sharing with the parameter');
	}

	@IsTest
	private static void shouldRejectInvalidDefinitions() {
		InvocableSoqlTest.QueryBuilder unknownField = new InvocableSoqlTest.QueryBuilder('Account');
		unknownField?.addCondition('Not_A_Field__c', 'EQUALS', 'x');
		InvocableSoqlTest.QueryBuilder unknownParent = new InvocableSoqlTest.QueryBuilder('Contact');
		unknownParent?.addCondition('Nope.Name', 'EQUALS', 'x');
		InvocableSoqlTest.QueryBuilder unknownOperator = new InvocableSoqlTest.QueryBuilder('Account');
		unknownOperator?.addCondition('Name', 'SOUNDS_LIKE', 'x');
		InvocableSoqlTest.QueryBuilder unknownSlot = new InvocableSoqlTest.QueryBuilder('Account');
		unknownSlot?.addSlotCondition('Name', 'EQUALS', 'text99');
		InvocableSoqlTest.QueryBuilder unknownSelectField = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name, (SELECT Id FROM Contacts)');
		InvocableSoqlTest.QueryBuilder unknownSortField = new InvocableSoqlTest.QueryBuilder('Account');
		unknownSortField?.addOrderBy('Nope__c', null, null);
		InvocableSoqlTest.QueryBuilder malformedDateLiteral = new InvocableSoqlTest.QueryBuilder('Account');
		malformedDateLiteral?.addDateLiteralCondition('CreatedDate', 'EQUALS', 'FOO_BAR:3');
		// Without TYPEOF, a polymorphic relationship only allows the Name object's fields:
		InvocableSoqlTest.QueryBuilder polymorphicField = new InvocableSoqlTest.QueryBuilder('Task')
			?.addField('Who.Birthdate');
		InvocableSoqlTest.QueryBuilder unknownAllFields = new InvocableSoqlTest.QueryBuilder('Contact')
			?.addField('Nope.*');
		InvocableSoqlTest.QueryBuilder missingObject = new InvocableSoqlTest.QueryBuilder('');
		InvocableSoql.Input missingDefinition = new InvocableSoql.Input();
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			unknownField?.toInput(),
			unknownParent?.toInput(),
			unknownOperator?.toInput(),
			unknownSlot?.toInput(),
			unknownSelectField?.toInput(),
			unknownSortField?.toInput(),
			malformedDateLiteral?.toInput(),
			polymorphicField?.toInput(),
			unknownAllFields?.toInput(),
			missingObject?.toInput(),
			missingDefinition
		};

		Test.startTest();
		List<Exception> errors = InvocableSoqlTest.captureErrors(inputs);
		Test.stopTest();

		Integer numRejected = InvocableSoqlTest.countRejected(errors);
		Assert.areEqual(inputs?.size(), numRejected, 'Accepted an invalid definition: ' + errors);
	}

	@IsTest
	private static void shouldBindBlankIdsAsNull() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact');
		// Flow's Blank Value is an empty string, which isn't an ID:
		query?.addCondition('AccountId', 'EQUALS', '');
		query?.addSlotCondition('AccountId', 'IN', 'textCollection1');
		InvocableSoql.Input input = query?.toInput();
		input.textCollection1 = new List<String>{ '' };

		Test.startTest();
		InvocableSoqlTest.invoke(input);
		Test.stopTest();

		Map<String, Object> binds = spy.queries?.get(0)?.binds;
		Assert.isNull(binds?.get('bind0'), 'A blank ID should bind as null');
		Assert.areEqual(new List<Id>{ null }, binds?.get('bind1'), 'Blank IDs should bind as null');
	}

	@IsTest
	private static void shouldBindDateCollections() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact');
		query?.addSlotCondition('Birthdate', 'IN', 'dateCollection1');
		query?.addSlotCondition('LastModifiedDate', 'IN', 'dateTimeCollection1');
		InvocableSoql.Input input = query?.toInput();
		List<Date> dates = new List<Date>{ Date.newInstance(2000, 1, 15) };
		input.dateCollection1 = dates;
		List<DateTime> dateTimes = new List<DateTime>{ DateTime.newInstanceGmt(2000, 1, 1, 12, 30, 0) };
		input.dateTimeCollection1 = dateTimes;

		Test.startTest();
		InvocableSoqlTest.invoke(input);
		Test.stopTest();

		Map<String, Object> binds = spy.queries?.get(0)?.binds;
		Assert.areEqual(dates, binds?.get('bind0'), 'Wrong dates');
		Assert.isInstanceOfType(binds?.get('bind1'), List<DateTime>.class, 'Wrong date/time list type');
		Assert.areEqual(dateTimes, binds?.get('bind1'), 'Wrong date/times');
	}

	@IsTest
	private static void shouldCoerceStaticValues() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		Id accountId = MockRecord.initRecordId(Account.SObjectType);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact');
		query?.addCondition('Birthdate', 'EQUALS', '2000-01-15');
		query?.addCondition('Account.AnnualRevenue', 'EQUALS', '1000.50');
		query?.addCondition('Account.NumberOfEmployees', 'LESS_OR_EQUAL', '50');
		query?.addCondition('LastModifiedDate', 'LESS_THAN', '2999-01-01T00:00:00Z');
		// 15-character IDs work too:
		String shortId = String.valueOf(accountId)?.left(15);
		query?.addCondition('AccountId', 'EQUALS', shortId);
		query?.addValuesCondition('Account.NumberOfEmployees', 'IN', new List<String>{ '50', '60' });

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		// SOQL binds are strictly typed, so each value takes its field's type:
		Map<String, Object> binds = spy.queries?.get(0)?.binds;
		Date expectedDate = Date.newInstance(2000, 1, 15);
		Assert.areEqual(expectedDate, binds?.get('bind0'), 'Wrong date');
		Assert.isInstanceOfType(binds?.get('bind1'), Decimal.class, 'Wrong currency type');
		Assert.isInstanceOfType(binds?.get('bind2'), Integer.class, 'Wrong whole number type');
		Assert.isInstanceOfType(binds?.get('bind3'), DateTime.class, 'Wrong date/time type');
		Assert.areEqual(accountId, binds?.get('bind4'), 'Wrong ID');
		InvocableSoqlTest.assertContains(output?.queryString, 'AccountId = \'' + accountId + '\'');
		InvocableSoqlTest.assertEndsWith(output?.queryString, 'Account.NumberOfEmployees IN (50, 60)');
	}

	@IsTest
	private static void shouldRejectFractionsForWholeNumberFields() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addSlotCondition('NumberOfEmployees', 'LESS_THAN', 'number1');
		InvocableSoql.Input input = query?.toInput();
		input.number1 = 42.5;

		Test.startTest();
		Exception caughtError = InvocableSoqlTest.captureError(input);
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, IllegalArgumentException.class, 'Wrong error: ' + caughtError);
	}

	@IsTest
	private static void shouldEscapeQuotesInQueryString() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addCondition('Name', 'NOT_EQUALS', 'O\'Brien');
		query?.addSlotCondition('Site', 'EQUALS', 'text1');

		Test.startTest();
		InvocableSoql.Output output = query?.invoke();
		Test.stopTest();

		Assert.areEqual(
			'SELECT Id, Name, Site FROM Account WHERE Name != \'O\\\'Brien\' AND Site = null',
			output?.queryString,
			'Wrong query'
		);
	}

	@IsTest
	private static void shouldListQueryableObjects() {
		Test.startTest();
		Map<String, InvocableSoql.ObjectOption> objectsByName = InvocableSoqlTest.indexObjects();
		Test.stopTest();

		String accountLabel = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)?.getLabel();
		Assert.areEqual(accountLabel, objectsByName?.get('Account')?.label, 'Wrong label');
		Boolean hasAggregateResult = objectsByName?.containsKey('AggregateResult');
		Assert.isFalse(hasAggregateResult, 'Listed an object that cannot be queried');
	}

	@IsTest
	private static void shouldLabelObjectsMissingALabelByApiName() {
		String missingLabel = '__MISSING LABEL__ PropertyFile - val Payment not found in section StandardFeedLabel';
		DescribeSObjectResult describe = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
		InvocableSoql.ObjectOption option = new InvocableSoql.ObjectOption(describe);

		Test.startTest();
		String label = option?.initLabel(missingLabel);
		Test.stopTest();

		Assert.areEqual('Account', label, 'Did not label the object by its API name');
	}

	@IsTest
	private static void shouldKeepRealObjectLabels() {
		DescribeSObjectResult describe = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
		InvocableSoql.ObjectOption option = new InvocableSoql.ObjectOption(describe);

		Test.startTest();
		String label = option?.initLabel('Customer');
		Test.stopTest();

		Assert.areEqual('Customer', label, 'Changed a real label');
	}

	@IsTest
	private static void shouldListFields() {
		Test.startTest();
		Map<String, InvocableSoql.FieldOption> fieldsByName = InvocableSoqlTest.indexFields('Contact');
		Test.stopTest();

		Assert.areEqual('Contact', fieldsByName?.get('Id')?.referenceTo, 'An ID holds its own object\'s IDs');
		InvocableSoql.FieldOption accountIdField = fieldsByName?.get('AccountId');
		Assert.areEqual('Account', accountIdField?.relationshipName, 'Wrong relationship name');
		Assert.areEqual('Account', accountIdField?.referenceTo, 'Wrong parent object');
		Assert.areEqual('REFERENCE', accountIdField?.type, 'Wrong type');
		Assert.isFalse(accountIdField?.isPolymorphic, 'AccountId only looks up to Account');
		InvocableSoql.FieldOption lastNameField = fieldsByName?.get('LastName');
		String lastNameLabel = Contact.LastName.getDescribe()?.getLabel();
		Assert.areEqual(lastNameLabel, lastNameField?.label, 'Wrong label');
		Assert.isTrue(lastNameField?.isFilterable, 'LastName is filterable');
		Assert.isTrue(lastNameField?.isSortable, 'LastName is sortable');
		Assert.isNull(lastNameField?.relationshipName, 'LastName is not a lookup');
		// Describe calls compound address fields filterable, but SOQL filters them only with DISTANCE():
		InvocableSoql.FieldOption mailingAddressField = fieldsByName?.get('MailingAddress');
		Assert.isFalse(mailingAddressField?.isFilterable, 'Offered an address field for conditions');
		InvocableSoql.FieldOption leadSourceField = fieldsByName?.get('LeadSource');
		Assert.areEqual('PICKLIST', leadSourceField?.type, 'Wrong type');
		Assert.isFalse(leadSourceField?.picklistValues?.isEmpty(), 'Missing picklist values');
		Assert.isNotNull(leadSourceField?.picklistValues?.get(0)?.value, 'Missing picklist value');
	}

	@IsTest
	private static void shouldListPolymorphicLookups() {
		Test.startTest();
		Map<String, InvocableSoql.FieldOption> fieldsByName = InvocableSoqlTest.indexFields('Task');
		Test.stopTest();

		InvocableSoql.FieldOption whoIdField = fieldsByName?.get('WhoId');
		Assert.isTrue(whoIdField?.isPolymorphic, 'WhoId looks up to Contacts and Leads');
		Assert.areEqual('Name', whoIdField?.referenceTo, 'Polymorphic lookups drill into Name');
	}

	@IsTest
	private static void shouldResolveMultiObjectLookupsAsSoqlDoes() {
		Test.startTest();
		Map<String, InvocableSoql.FieldOption> fieldsByName = InvocableSoqlTest.indexFields('Document');
		Test.stopTest();

		// FolderId holds Folder or User IDs, but SOQL resolves it to Folder:
		InvocableSoql.FieldOption folderIdField = fieldsByName?.get('FolderId');
		Assert.isTrue(folderIdField?.isPolymorphic, 'FolderId looks up to Folders and Users');
		Assert.areEqual('Folder', folderIdField?.referenceTo, 'Wrong parent object for a multi-object lookup');
	}

	@IsTest
	private static void shouldResolveNamePointingLookupsToName() {
		Test.startTest();
		Map<String, InvocableSoql.FieldOption> fieldsByName = InvocableSoqlTest.indexFields('AccountHistory');
		Test.stopTest();

		// CreatedById only holds User IDs, but SOQL resolves it to Name:
		InvocableSoql.FieldOption createdByIdField = fieldsByName?.get('CreatedById');
		Assert.isTrue(createdByIdField?.isPolymorphic, 'A name-pointing lookup takes any object\'s records');
		Assert.areEqual('Name', createdByIdField?.referenceTo, 'Name-pointing lookups drill into Name');
	}

	@IsTest
	private static void shouldResolveNamePointingLookupsAsSoqlDoes() {
		Test.startTest();
		Map<String, InvocableSoql.FieldOption> fieldsByName = InvocableSoqlTest.indexFields('ObjectPermissions');
		Test.stopTest();

		// ParentId is name-pointing too, but SOQL resolves it to PermissionSet, so it only takes permission sets:
		InvocableSoql.FieldOption parentIdField = fieldsByName?.get('ParentId');
		Assert.areEqual('PermissionSet', parentIdField?.referenceTo, 'Wrong parent object');
		Assert.isFalse(parentIdField?.isPolymorphic, 'ParentId only takes permission sets');
	}

	@IsTest
	private static void shouldThrowAuraHandledExceptionForUnknownObject() {
		Test.startTest();
		try {
			InvocableSoql.getFields('Not_An_Object__c');
			Assert.fail('Did not throw a System.AuraHandledException');
		} catch (System.AuraHandledException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldSelectAllFieldsOfTheObjectAndItsParents() {
		InvocableSoql.Query query = new InvocableSoqlTest.QueryBuilder('Contact')
			?.addField('*')
			?.addField('Account.Owner.*')
			?.addField('Account.Name')
			?.toInput()
			?.parseQuery();

		Test.startTest();
		Soql soql = query?.toSoql(InvocableSoqlTest.NO_VALUES, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Set<String> selectedFields = soql?.selectClauses;
		Boolean hasContactField = selectedFields?.contains('LastName');
		Boolean hasOwnerField = selectedFields?.contains('Account.Owner.Name');
		Boolean hasNamedField = selectedFields?.contains('Account.Name');
		Assert.isTrue(hasContactField, 'Did not select all of the contact\'s fields');
		Assert.isTrue(hasOwnerField, 'Did not select all of the account owner\'s fields');
		Assert.isTrue(hasNamedField, 'Did not keep a named parent field');
	}

	@IsTest
	private static void shouldShowAllFieldsInTheQueryString() {
		InvocableSoql.Query query = new InvocableSoqlTest.QueryBuilder('Contact')
			?.addField('*')
			?.addField('Account.Owner.*')
			?.addField('Account.Name')
			?.toInput()
			?.parseQuery();

		Test.startTest();
		String queryString = query?.toQueryString(InvocableSoqlTest.NO_VALUES, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Boolean hasOwnerField = queryString?.contains('Account.Owner.Email');
		Assert.isTrue(hasOwnerField, 'Did not show all of the account owner\'s fields: ' + queryString);
	}

	@IsTest
	private static void shouldIgnoreAConditionErrorTheEditorSaves() {
		// The editor saves a row's slot error, so a reopened editor still flags it
		String savedError = 'This action takes up to 5 resources of this type.';
		InvocableSoql.Input input = new InvocableSoql.Input();
		input.queryDefinition =
			'{"objectApiName":"Contact","conditions":[{"field":"LastName","operator":"EQUALS","error":"' +
			savedError +
			'"}]}';

		Test.startTest();
		InvocableSoql.Query query = input?.parseQuery();
		Test.stopTest();

		Assert.areEqual('LastName', query?.conditions?.get(0)?.field, 'Did not parse the condition');
	}

	@IsTest
	private static void shouldLetPluginsAddConditionsToQueriesWithoutAny() {
		InvocableSoql.Query query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.toInput()
			?.parseQuery();
		Soql builder = query?.toSoql(InvocableSoqlTest.NO_VALUES, System.AccessLevel.SYSTEM_MODE);

		Test.startTest();
		// A SOQL plugin can add conditions to any query before it runs:
		builder?.addWhere(Account.Name, Soql.EQUALS, 'Acme');
		Test.stopTest();

		Boolean isAdded = builder?.toString()?.endsWith(' WHERE Name = \'Acme\'');
		Assert.isTrue(isAdded, 'Wrong query: ' + builder);
	}

	@IsTest
	private static void shouldGroupAnyConditionLogicApartFromAddedConditions() {
		InvocableSoqlTest.QueryBuilder definition = new InvocableSoqlTest.QueryBuilder('Account');
		definition?.setConditionLogic('OR');
		definition?.addCondition('Name', 'EQUALS', 'Acme');
		definition?.addCondition('Name', 'EQUALS', 'Beta');
		InvocableSoql.Input input = definition?.toInput();
		InvocableSoql.Query query = input?.parseQuery();
		List<Object> values = query?.resolveValues(input);
		Soql builder = query?.toSoql(values, System.AccessLevel.SYSTEM_MODE);

		Test.startTest();
		// A SOQL plugin's condition must apply to every record the logic finds, not just its last condition's:
		builder?.addWhere(Account.Site, Soql.EQUALS, 'East');
		Test.stopTest();

		String expected = ' WHERE (Name = :bind0 OR Name = :bind1) AND Site = \'East\'';
		Boolean isGrouped = builder?.toString()?.endsWith(expected);
		Assert.isTrue(isGrouped, 'Wrong query: ' + builder);
	}

	@IsTest
	private static void shouldCheckNullsWithTrueOrFalseFromResources() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')?.addField('Name');
		query?.addSlotCondition('Phone', 'IS_NULL', 'boolean1');
		List<InvocableSoql.Input> inputs = query?.toInputs(3);
		inputs.get(0).boolean1 = true;
		inputs.get(1).boolean1 = false;
		// An unset resource checks for null, like a definition with no value
		inputs.get(2).boolean1 = null;

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		String queryPrefix = 'SELECT Id, Name, Phone FROM Account WHERE ';
		Assert.areEqual(queryPrefix + 'Phone = null', outputs?.get(0)?.queryString, 'Wrong query for true');
		Assert.areEqual(queryPrefix + 'Phone != null', outputs?.get(1)?.queryString, 'Wrong query for false');
		Assert.areEqual(queryPrefix + 'Phone = null', outputs?.get(2)?.queryString, 'Wrong query for no value');
	}

	@IsTest
	private static void shouldShareOneQueryForIdenticalInterviews() {
		Account acme = InvocableSoqlTest.initAccount('Acme', null);
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{ acme });
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		List<InvocableSoql.Input> inputs = query?.toTextInputs(new List<String>{ 'Acme' }, 200);

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.areEqual(200, outputs?.size(), 'Wrong # of outputs');
		for (InvocableSoql.Output output : outputs) {
			Assert.areEqual(acme, output?.record, 'Wrong record');
		}
	}

	@IsTest
	private static void shouldMergeVaryingEquals() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		// Text compares case-insensitively, like SOQL:
		List<InvocableSoql.Input> inputs = query?.toTextInputs(new List<String>{ 'acme', 'Beta', 'Nope', 'ACME' });

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		List<Object> boundNames = (List<Object>) spy.queries?.get(0)?.binds?.get('bind0');
		Set<Object> expectedNames = new Set<Object>{ 'acme', 'Beta', 'Nope', 'ACME' };
		Set<Object> queriedNames = new Set<Object>(boundNames);
		Assert.areEqual(expectedNames, queriedNames, 'Did not query every name');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(2), 'Wrong 3rd output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(3), 'Wrong 4th output');
		// Each interview's query string shows its own value, not the merged ones:
		InvocableSoqlTest.assertEndsWith(outputs?.get(1)?.queryString, 'WHERE Name = \'Beta\'');
	}

	@IsTest
	private static void shouldMergeVaryingCollections() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'IN', 'textCollection1');
		InvocableSoql.Input firstInput = query?.toInput();
		// A duplicate value doesn't duplicate its record:
		firstInput.textCollection1 = new List<String>{ 'Acme', 'Beta', 'acme' };
		InvocableSoql.Input secondInput = query?.toInput();
		secondInput.textCollection1 = new List<String>{ 'Beta', 'Gamma' };
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ firstInput, secondInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		List<String> firstNames = InvocableSoqlTest.getNames(outputs?.get(0));
		firstNames?.sort();
		List<String> secondNames = InvocableSoqlTest.getNames(outputs?.get(1));
		secondNames?.sort();
		Assert.areEqual(new List<String>{ 'Acme', 'Beta' }, firstNames, 'Wrong 1st output');
		Assert.areEqual(new List<String>{ 'Beta', 'Gamma' }, secondNames, 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMergeVaryingRecordCollections() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		List<Contact> contacts = new List<Contact>{
			new Contact(AccountId = accounts?.get(0)?.Id, LastName = 'Acme Contact'),
			new Contact(AccountId = accounts?.get(1)?.Id, LastName = 'Beta Contact')
		};
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(contacts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('LastName');
		query?.addSlotCondition('AccountId', 'IN', 'recordCollection1');
		InvocableSoql.Input firstInput = query?.toInput();
		firstInput.recordCollection1 = new List<Account>{ accounts?.get(0) };
		InvocableSoql.Input secondInput = query?.toInput();
		secondInput.recordCollection1 = new List<Account>{ accounts?.get(1), accounts?.get(2) };
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ firstInput, secondInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		List<Object> boundIds = (List<Object>) spy.queries?.get(0)?.binds?.get('bind0');
		Set<Object> expectedIds = new Set<Object>{ accounts?.get(0)?.Id, accounts?.get(1)?.Id, accounts?.get(2)?.Id };
		Set<Object> queriedIds = new Set<Object>(boundIds);
		Assert.areEqual(expectedIds, queriedIds, 'Did not query every record\'s ID');
		Assert.areEqual(new List<SObject>{ contacts?.get(0) }, outputs?.get(0)?.records, 'Wrong 1st output');
		Assert.areEqual(new List<SObject>{ contacts?.get(1) }, outputs?.get(1)?.records, 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMergeVaryingParentFields() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		List<Contact> contacts = new List<Contact>{
			new Contact(Account = accounts?.get(0), LastName = 'Acme Contact'),
			new Contact(Account = accounts?.get(1), LastName = 'Beta Contact'),
			new Contact(LastName = 'Orphan')
		};
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(contacts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('LastName');
		query?.addSlotCondition('Account.Name', 'EQUALS', 'text1');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('Acme'),
			query?.toTextInput('Beta')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.areEqual(new List<SObject>{ contacts?.get(0) }, outputs?.get(0)?.records, 'Wrong 1st output');
		Assert.areEqual(new List<SObject>{ contacts?.get(1) }, outputs?.get(1)?.records, 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMergeSimpleLikePatterns() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'LIKE', 'text1')
			?.toTextInputs(new List<String>{ '%CME', 'be%', '%amm%', 'gamma', '%' });

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong ends with');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong starts with');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(2), 'Wrong contains');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(3), 'Wrong exact');
		Assert.areEqual(3, outputs?.get(4)?.records?.size(), 'Wrong match-all: ' + outputs?.get(4)?.records);
	}

	@IsTest
	private static void shouldMergeContainsPatterns() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'CONTAINS', 'text1')
			?.toTextInputs(new List<String>{ 'et', 'a_', 'A' });

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(0), 'Wrong 1st');
		// Escaped wildcards match literally, in SOQL and in the split:
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(1), 'Wrong 2nd');
		Assert.areEqual(3, outputs?.get(2)?.records?.size(), 'Wrong 3rd: ' + outputs?.get(2)?.records);
	}

	@IsTest
	private static void shouldMergeBlankPatternsAsBlankFields() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'CONTAINS', 'text1');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('as'),
			query?.toTextInput(null)
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// A blank value binds `LIKE null`, which SOQL matches to blank fields:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(1), 'Wrong blank output');
	}

	@IsTest
	private static void shouldBindEmptyTextPatternsAsNull() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		// Flow's Empty String is as blank as an unset resource, so it matches blank fields, not every value:
		query?.addCondition('Site', 'CONTAINS', '');
		query?.addCondition('Site', 'STARTS_WITH', '');
		query?.addCondition('Site', 'ENDS_WITH', '');

		Test.startTest();
		query?.invoke();
		Test.stopTest();

		Map<String, Object> binds = spy.queries?.get(0)?.binds;
		Assert.isNull(binds?.get('bind0'), 'Empty Contains should bind as null');
		Assert.isNull(binds?.get('bind1'), 'Empty Starts With should bind as null');
		Assert.isNull(binds?.get('bind2'), 'Empty Ends With should bind as null');
	}

	@IsTest
	private static void shouldRunComplexLikePatternsSeparately() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'LIKE', 'text1');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('A%e'),
			query?.toTextInput('B_ta'),
			query?.toTextInput('Gam\\%'),
			query?.toTextInput('gamma')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// The two patterns with inner wildcards run alone; an escaped wildcard is literal,
		// so 'Gam\\%' merges with 'gamma':
		Assert.areEqual(3, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertEndsWith(outputs?.get(0)?.queryString, 'WHERE Name LIKE \'A%e\'');
		InvocableSoqlTest.assertEndsWith(outputs?.get(1)?.queryString, 'WHERE Name LIKE \'B_ta\'');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(2), 'Wrong 3rd output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(3), 'Wrong 4th output');
	}

	@IsTest
	private static void shouldMergeSeveralVaryingConditions() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		query?.addSlotCondition('Site', 'EQUALS', 'text2');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('Acme', 'East'),
			query?.toTextInput('Beta', 'West'),
			query?.toTextInput('Acme', 'West')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Each condition binds every interview's values, so the query reads Acme and Beta at both sites:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		List<Object> boundSites = (List<Object>) spy.queries?.get(0)?.binds?.get('bind1');
		Set<Object> queriedSites = new Set<Object>(boundSites);
		Assert.areEqual(new Set<Object>{ 'East', 'West' }, queriedSites, 'Wrong merged sites');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(2), 'Wrong 3rd output');
		InvocableSoqlTest.assertEndsWith(outputs?.get(0)?.queryString, 'Name = \'Acme\' AND Site = \'East\'');
	}

	@IsTest
	private static void shouldMergeVaryingEqualsWithPrefixes() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		query?.addSlotCondition('Name', 'STARTS_WITH', 'text2');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('East', 'ac'),
			query?.toTextInput('West', 'ga')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong East output');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(1), 'Wrong West output');
	}

	@IsTest
	private static void shouldMergeAnyConditionLogic() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		query?.addSlotCondition('Site', 'EQUALS', 'text2');
		query?.setConditionLogic('OR');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('Acme', 'West'),
			query?.toTextInput('Beta', 'West'),
			query?.toTextInput('Gamma', 'East')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// The query matches any interview's values, then each row is checked against each interview's logic:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Beta' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Gamma' }, outputs?.get(2), 'Wrong 3rd output');
		InvocableSoqlTest.assertContains(outputs?.get(0)?.queryString, 'Name = \'Acme\' OR Site = \'West\'');
	}

	@IsTest
	private static void shouldMergeCustomConditionLogic() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		query?.addSlotCondition('Site', 'EQUALS', 'text2');
		// A static condition under OR is checked in Apex too, since a row can match through another branch:
		query?.addCondition('Name', 'EQUALS', 'Beta');
		query?.setConditionLogic('1 OR (2 AND NOT 3)');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('Acme', 'West'),
			query?.toTextInput('Gamma', 'East')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		String mergedQuery = spy.queries?.get(0)?.toString();
		InvocableSoqlTest.assertEndsWith(mergedQuery, '(Name = :bind0 OR (Site = :bind1 AND (NOT Name = :bind2)))');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Gamma' }, outputs?.get(1), 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldCheckNestedLogicForEachInterview() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		query?.addSlotCondition('Name', 'CONTAINS', 'text2');
		query?.addCondition('Name', 'EQUALS', 'Gamma');
		query?.addSlotCondition('Name', 'NOT_EQUALS', 'text3');
		query?.setConditionLogic('1 AND ((2 AND 4) OR 3)');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('East', 'cm'),
			query?.toTextInput('West', 'et'),
			query?.toTextInput('', 'zz')
		};
		inputs.get(0).text3 = 'Zeta';
		inputs.get(1).text3 = 'Beta';
		inputs.get(2).text3 = 'Zeta';

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Each row is looked up by site, then checked against the rest of each interview's logic:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(2), 'Wrong 3rd output');
	}

	@IsTest
	private static void shouldRunVaryingConditionsUnderNotSeparately() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		query?.setConditionLogic('NOT 1');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('Acme'),
			query?.toTextInput('Beta')
		};

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Matching any interview's values can't widen a negated condition, since NOT narrows what it widens:
		Assert.areEqual(2, spy.queries?.size(), 'Wrong # of queries');
	}

	@IsTest
	private static void shouldRunDateLiteralsUnderOrSeparately() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1')
			?.addDateLiteralCondition('CreatedDate', 'EQUALS', 'LAST_N_DAYS:30')
			?.setConditionLogic('OR')
			?.toTextInputs(new List<String>{ 'Acme', 'Zeta' });

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Apex can't check a date literal, so it can only merge where every row the query returns already passes it:
		Assert.areEqual(2, spy.queries?.size(), 'Wrong # of queries');
	}

	@IsTest
	private static void shouldMergeDateLiteralsUnderAnd() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1')
			?.addDateLiteralCondition('CreatedDate', 'EQUALS', 'LAST_N_DAYS:30')
			?.setConditionLogic('AND')
			?.toTextInputs(new List<String>{ 'Acme', 'Zeta' });

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Under AND, every row the merged query returns already passes the date literal:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
	}

	@IsTest
	private static void shouldRunTextRangesSeparately() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'GREATER_THAN', 'text1')
			?.toTextInputs(new List<String>{ 'Acme', 'Zeta' });

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Text ranges follow SOQL's sort order, which Apex can't reproduce:
		Assert.areEqual(2, spy.queries?.size(), 'Wrong # of queries');
	}

	@IsTest
	private static void shouldMergeWithLimitAndOffset() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		Account delta = InvocableSoqlTest.initAccount('Delta', 'East');
		Account echo = InvocableSoqlTest.initAccount('Echo', 'East');
		accounts?.add(delta);
		accounts?.add(echo);
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		query?.setRowLimit(1);
		query?.setRowOffset(1);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('East'),
			query?.toTextInput('West')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// The merged query takes every row, then each interview skips and keeps its own, in query order:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.isNull(spy.queries?.get(0)?.rowLimit, 'Merged query kept the limit');
		Assert.isNull(spy.queries?.get(0)?.rowOffset, 'Merged query kept the offset');
		InvocableSoqlTest.assertNames(new List<String>{ 'Delta' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertEndsWith(outputs?.get(0)?.queryString, 'Site = \'East\' LIMIT 1 OFFSET 1');
	}

	@IsTest
	private static void shouldMergeWhenEachInterviewExcludesItsOwnRecord() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		Id firstId = MockRecord.initRecordId(Contact.SObjectType);
		Id secondId = MockRecord.initRecordId(Contact.SObjectType);
		Id thirdId = MockRecord.initRecordId(Contact.SObjectType);
		List<Contact> contacts = new List<Contact>{
			new Contact(Id = firstId, AccountId = accounts?.get(0)?.Id, LastName = 'A'),
			new Contact(Id = secondId, AccountId = accounts?.get(0)?.Id, LastName = 'B'),
			new Contact(Id = thirdId, AccountId = accounts?.get(1)?.Id, LastName = 'C')
		};
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(contacts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('LastName');
		query?.addSlotCondition('AccountId', 'EQUALS', 'text1');
		query?.addSlotCondition('Id', 'NOT_EQUALS', 'text2');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{};
		for (Contact contact : contacts) {
			InvocableSoql.Input input = query?.toTextInput(contact?.AccountId, contact?.Id);
			inputs?.add(input);
		}

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// The merged query leaves out Id != so each interview still sees the batch's other records, then drops its own:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		String mergedQuery = spy.queries?.get(0)?.toString();
		InvocableSoqlTest.assertEndsWith(mergedQuery, 'WHERE AccountId = :bind0 AND Id != null');
		Boolean isLeftOutBound = spy.queries?.get(0)?.binds?.containsKey('bind1');
		Assert.isFalse(isLeftOutBound, 'Merged query bound the left-out condition');
		Assert.areEqual(new List<SObject>{ contacts?.get(1) }, outputs?.get(0)?.records, 'Wrong 1st output');
		Assert.areEqual(new List<SObject>{ contacts?.get(0) }, outputs?.get(1)?.records, 'Wrong 2nd output');
		Assert.areEqual(new List<SObject>{}, outputs?.get(2)?.records, 'Wrong 3rd output');
		InvocableSoqlTest.assertEndsWith(outputs?.get(0)?.queryString, 'Id != \'' + contacts?.get(0)?.Id + '\'');
	}

	@IsTest
	private static void shouldMergePatternsAndExcludedIdsInARealQuery() {
		// A real query, since only the database checks the merged `Name LIKE :list` bind and its `Id != null` stand-in
		DatabaseLayer.useRealSoql();
		Account acme = new Account(Name = 'Acme');
		Account beta = new Account(Name = 'Beta');
		insert as system new List<Account>{ acme, beta };
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'CONTAINS', 'text1');
		query?.addSlotCondition('Id', 'NOT_EQUALS', 'text2');
		// Each interview excludes the other's record, so the merged query reads both, and each keeps only its own:
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('cm', beta.Id),
			query?.toTextInput('et', acme.Id)
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Integer numQueries = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(1, numQueries, 'Did not merge the interviews');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
	}

	// A record-triggered flow on Contact gets each contact's siblings: `AccountId = {!$Record.AccountId}`. Flow sends a
	// trigger batch of 200 interviews in one call, and a batch that ran one query each would exceed the SOQL limit
	@IsTest
	private static void shouldRunOneQueryForATriggerBatch() {
		InvocableSoqlTest.TriggerBatch batch = new InvocableSoqlTest.TriggerBatch(40);
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(batch.contacts);
		InvocableSoqlTest.QueryBuilder query = batch?.initSiblingQuery();
		List<InvocableSoql.Input> inputs = batch?.toInputs(query);

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// The contacts with no account merge too, as a blank among the accounts:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		batch?.assertSiblings(outputs);
	}

	@IsTest
	private static void shouldRunOneQueryForATriggerBatchExcludingEachRecord() {
		InvocableSoqlTest.TriggerBatch batch = new InvocableSoqlTest.TriggerBatch(40);
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(batch.contacts);
		List<InvocableSoql.Input> inputs = batch?.toInputsExcludingSelf();

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		batch?.assertSiblingsExcludingSelf(outputs);
	}

	@IsTest
	private static void shouldRunOneQueryForATriggerBatchWithNoAccounts() {
		InvocableSoqlTest.TriggerBatch batch = new InvocableSoqlTest.TriggerBatch(0);
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(batch.contacts);
		List<InvocableSoql.Input> inputs = batch?.toInputsExcludingSelf();

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Every contact shares a blank account, so only their own IDs differ:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		batch?.assertSiblingsExcludingSelf(outputs);
	}

	@IsTest
	private static void shouldRunOneQueryForATriggerBatchWithALimit() {
		InvocableSoqlTest.TriggerBatch batch = new InvocableSoqlTest.TriggerBatch(200);
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(batch.contacts);
		InvocableSoqlTest.QueryBuilder query = batch?.initSiblingQuery();
		query?.setRowLimit(1);
		List<InvocableSoql.Input> inputs = batch?.toInputs(query);

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Each contact gets its account's first contact, in query order:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		batch?.assertFirstSiblings(outputs);
	}

	// A record-triggered flow on Contact gets accounts by the contact's title, as users type it: case, accents, quotes,
	// wildcards, and backslashes. Each title's expected rows are what SOQL returned for it alone, in a scratch org
	@IsTest
	private static void shouldRunOneQueryForATriggerBatchOfText() {
		List<Account> accounts = InvocableSoqlTest.initTextAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		List<InvocableSoql.Input> inputs = query?.toTextInputs(InvocableSoqlTest.TITLES, 200);
		Map<String, List<String>> expectedNamesByTitle = new Map<String, List<String>>{
			'acme corp' => new List<String>{ 'Acme Corp', 'ACME CORP' },
			'ACME Corp' => new List<String>{ 'Acme Corp', 'ACME CORP' },
			'Acme Corporation' => new List<String>{ 'Acme Corporation' },
			'café noir' => new List<String>{ 'Café Noir', 'CAFÉ NOIR' },
			'O\'Brien & Sons' => new List<String>{ 'O\'Brien & Sons' },
			'50% Off_Co' => new List<String>{ '50% Off_Co' },
			'50% off_co' => new List<String>{ '50% Off_Co' },
			'Back\\slash Ltd' => new List<String>{ 'Back\\slash Ltd' },
			'Zeta' => new List<String>{ 'Zeta' },
			'zeta' => new List<String>{ 'Zeta' }
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Every title merges, including the blank one; the rest match nothing:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNamesByTitle(expectedNamesByTitle, inputs, outputs);
	}

	@IsTest
	private static void shouldMergeATriggerBatchOfTextPrefixes() {
		List<Account> accounts = InvocableSoqlTest.initTextAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'STARTS_WITH', 'text1');
		List<InvocableSoql.Input> inputs = query?.toTextInputs(InvocableSoqlTest.TITLES, 200);
		Map<String, List<String>> expectedNamesByTitle = new Map<String, List<String>>{
			'acme corp' => new List<String>{ 'Acme Corp', 'ACME CORP', 'Acme Corporation' },
			'ACME Corp' => new List<String>{ 'Acme Corp', 'ACME CORP', 'Acme Corporation' },
			'Acme Corporation' => new List<String>{ 'Acme Corporation' },
			'café noir' => new List<String>{ 'Café Noir', 'CAFÉ NOIR' },
			'O\'Brien & Sons' => new List<String>{ 'O\'Brien & Sons' },
			'50% Off_Co' => new List<String>{ '50% Off_Co' },
			'50% off_co' => new List<String>{ '50% Off_Co' },
			'Back\\slash Ltd' => new List<String>{ 'Back\\slash Ltd' },
			'Zeta' => new List<String>{ 'Zeta', 'zeta labs' },
			'zeta' => new List<String>{ 'Zeta', 'zeta labs' },
			'Acme' => new List<String>{ 'Acme Corp', 'ACME CORP', 'Acme Corporation' },
			'50%' => new List<String>{ '50% Off_Co', '50% Offer' },
			'Caf' => new List<String>{ 'Café Noir', 'CAFÉ NOIR' },
			'o\'' => new List<String>{ 'O\'Brien & Sons' },
			'Back\\' => new List<String>{ 'Back\\slash Ltd' }
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// A blank pattern merges too, and matches blank names, of which there are none:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNamesByTitle(expectedNamesByTitle, inputs, outputs);
	}

	@IsTest
	private static void shouldMergeWhenOnlyNotEqualsVaries() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'NOT_EQUALS', 'text1');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('Acme'),
			query?.toTextInput('beta')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Like Get Records, with no other condition to merge on, the query reads every row, and Apex drops each value:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		String mergedQuery = spy.queries?.get(0)?.toString();
		InvocableSoqlTest.assertEndsWith(mergedQuery, 'WHERE Id != null');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta', 'Gamma' }, outputs?.get(0), 'Wrong 1st');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Gamma' }, outputs?.get(1), 'Wrong 2nd');
	}

	@IsTest
	private static void shouldLimitAMergedQueryThatOnlyExcludesIds() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Id', 'NOT_EQUALS', 'text1');
		query?.setRowLimit(1);
		query?.setRowOffset(1);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput(accounts?.get(0)?.Id),
			query?.toTextInput(accounts?.get(1)?.Id)
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Each ID excludes one row at most, so every interview's rows are within its limit, offset, and one more:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.areEqual(3, spy.queries?.get(0)?.rowLimit, 'Wrong merged limit');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(1), 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldLimitAMergedQueryByTheMostIdsAnyInterviewExcludes() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Id', 'NOT_IN', 'textCollection1');
		query?.setRowLimit(1);
		InvocableSoql.Input firstInput = query?.toInput();
		firstInput.textCollection1 = new List<String>{ accounts?.get(0)?.Id, accounts?.get(1)?.Id };
		InvocableSoql.Input secondInput = query?.toInput();
		secondInput.textCollection1 = new List<String>{ accounts?.get(0)?.Id };
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ firstInput, secondInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.areEqual(3, spy.queries?.get(0)?.rowLimit, 'Wrong merged limit');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldNotLimitAMergedQueryThatExcludesOtherFields() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'NOT_EQUALS', 'text1');
		query?.setRowLimit(1);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('Acme'),
			query?.toTextInput('Beta')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// A name can exclude any number of rows, so no limit is sure to leave each interview its rows:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.isNull(spy.queries?.get(0)?.rowLimit, 'Merged query has a limit');
		List<String> firstNames = InvocableSoqlTest.getNames(outputs?.get(0));
		List<String> secondNames = InvocableSoqlTest.getNames(outputs?.get(1));
		Assert.areEqual(new List<String>{ 'Beta' }, firstNames, 'Wrong 1st output');
		Assert.areEqual(new List<String>{ 'Acme' }, secondNames, 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMergeLockedRowsByEquals() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		query?.setUsage('FOR_UPDATE');
		List<InvocableSoql.Input> inputs = query?.toTextInputs(new List<String>{ 'East', 'West' });

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// The merged query locks only rows some interview locks on its own:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMergeLockedRowsByIdWithALimit() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Id', 'EQUALS', 'text1');
		query?.setUsage('FOR_UPDATE');
		query?.setRowLimit(1);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput(accounts?.get(0)?.Id),
			query?.toTextInput(accounts?.get(1)?.Id)
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Each ID finds one row at most, so the merged query locks only rows the interviews lock on their own:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldNotMergeLockedRowsByIdUnderOr() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Id', 'EQUALS', 'text1');
		query?.addCondition('Site', 'EQUALS', 'East');
		query?.setConditionLogic('1 OR 2');
		query?.setUsage('FOR_UPDATE');
		query?.setRowLimit(1);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput(accounts?.get(1)?.Id),
			query?.toTextInput(accounts?.get(2)?.Id)
		};

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Under OR, each interview can find more than its ID's row, so a merged query would lock every East account:
		Assert.areEqual(2, spy.queries?.size(), 'Wrong # of queries');
	}

	@IsTest
	private static void shouldNotMergeLockedRowsByNotEquals() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'NOT_EQUALS', 'text1');
		query?.setUsage('FOR_UPDATE');
		List<InvocableSoql.Input> inputs = query?.toTextInputs(new List<String>{ 'East', 'West' });

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		// A merged query would leave the condition out, and lock every row:
		Assert.areEqual(2, spy.queries?.size(), 'Wrong # of queries');
	}

	@IsTest
	private static void shouldNotMergeLockedRowsWithALimit() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		query?.setUsage('FOR_UPDATE');
		query?.setRowLimit(1);
		List<InvocableSoql.Input> inputs = query?.toTextInputs(new List<String>{ 'East', 'West' });

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		// A merged query reads past each interview's limit, and would lock every match:
		Assert.areEqual(2, spy.queries?.size(), 'Wrong # of queries');
	}

	@IsTest
	private static void shouldMergeOnObjectsThatRejectSomeDefaultFields() {
		// A real query, since only the database rejects selecting Id or UserId from UserRecordAccess
		DatabaseLayer.useRealSoql();
		List<Account> accounts = new List<Account>{ new Account(Name = 'Acme'), new Account(Name = 'Beta') };
		insert as system accounts;
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('UserRecordAccess')
			?.addField('HasReadAccess')
			?.addSlotCondition('UserId', 'EQUALS', 'text1');
		query?.addSlotCondition('RecordId', 'EQUALS', 'text2');
		Id userId = UserInfo.getUserId();
		Id firstAccountId = accounts?.get(0)?.Id;
		Id secondAccountId = accounts?.get(1)?.Id;
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput(userId, firstAccountId),
			query?.toTextInput(userId, secondAccountId)
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Integer numQueries = Limits.getQueries();
		Test.stopTest();

		Object firstRecordId = outputs?.get(0)?.record?.get('RecordId');
		Object secondRecordId = outputs?.get(1)?.record?.get('RecordId');
		String queryString = outputs?.get(0)?.queryString;
		Boolean isExpectedSelect = queryString?.startsWith('SELECT HasReadAccess, RecordId FROM UserRecordAccess ');
		Assert.areEqual(1, numQueries, 'Did not merge the interviews');
		Assert.areEqual(firstAccountId, firstRecordId, 'Wrong 1st record');
		Assert.areEqual(secondAccountId, secondRecordId, 'Wrong 2nd record');
		Assert.isTrue(isExpectedSelect, 'Wrong SELECT: ' + queryString);
	}

	@IsTest
	private static void shouldNotMergeOnFieldsItCannotSelect() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		// Lower case, since SOQL field names ignore case:
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('UserRecordAccess')
			?.addField('HasReadAccess')
			?.addSlotCondition('userid', 'EQUALS', 'text1');
		query?.addSlotCondition('RecordId', 'EQUALS', 'text2');
		Id recordId = MockRecord.initRecordId(Account.SObjectType);
		Id userId = UserInfo.getUserId();
		Id otherUserId = MockRecord.initRecordId(User.SObjectType);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput(userId, recordId),
			query?.toTextInput(otherUserId, recordId)
		};

		Test.startTest();
		InvocableSoql.invoke(inputs);
		Test.stopTest();

		Set<String> selectedFields = spy.queries?.get(0)?.selectClauses;
		// Splitting merged rows by user would need UserId, which UserRecordAccess can't select:
		Assert.areEqual(2, spy.queries?.size(), 'Wrong # of queries');
		Assert.areEqual(new Set<String>{ 'HasReadAccess', 'RecordId' }, selectedFields, 'Wrong SELECT');
	}

	@IsTest
	private static void shouldMergeVaryingTextNotEquals() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		query?.addSlotCondition('Name', 'NOT_EQUALS', 'text2');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('East', 'acme'),
			query?.toTextInput('West', 'Gamma')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Not Equals can't widen to every interview's values, so the query leaves it out, and Apex drops each value:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		String mergedQuery = spy.queries?.get(0)?.toString();
		InvocableSoqlTest.assertEndsWith(mergedQuery, 'WHERE Site = :bind0 AND Id != null');
		Boolean isLeftOutBound = spy.queries?.get(0)?.binds?.containsKey('bind1');
		Assert.isFalse(isLeftOutBound, 'Merged query bound the left-out condition');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMergeVaryingNullChecksAndNotIn() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'IS_NULL', 'boolean1');
		query?.addSlotCondition('Name', 'NOT_IN', 'textCollection1');
		query?.addSlotCondition('Site', 'IS_NULL', 'boolean2');
		query?.setConditionLogic('1 AND 2 AND 3');
		query?.setRowLimit(1);
		List<InvocableSoql.Input> inputs = query?.toInputs(3);
		inputs.get(0).boolean1 = true;
		inputs.get(0).boolean2 = true;
		inputs.get(0).textCollection1 = new List<String>{ 'Gamma' };
		inputs.get(1).boolean1 = false;
		inputs.get(1).boolean2 = false;
		inputs.get(1).textCollection1 = new List<String>{ 'acme' };
		inputs.get(2).boolean1 = true;
		inputs.get(2).boolean2 = true;

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{}, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(2), 'Wrong 3rd output');
	}

	@IsTest
	private static void shouldMergeRanges() {
		Id oldId = MockRecord.initRecordId(Contact.SObjectType);
		Id newId = MockRecord.initRecordId(Contact.SObjectType);
		Id blankId = MockRecord.initRecordId(Contact.SObjectType);
		Date oldBirthdate = Date.newInstance(1990, 1, 1);
		Date newBirthdate = Date.newInstance(2000, 1, 1);
		List<Contact> contacts = new List<Contact>{
			new Contact(Id = oldId, Birthdate = oldBirthdate),
			new Contact(Id = newId, Birthdate = newBirthdate),
			new Contact(Id = blankId)
		};
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(contacts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact');
		query?.addSlotCondition('Birthdate', 'GREATER_THAN', 'date1');
		// With a limit, the split drops each interview once it has its row:
		query?.setRowLimit(1);
		List<InvocableSoql.Input> inputs = query?.toInputs(3);
		inputs.get(0).date1 = Date.newInstance(1995, 1, 1);
		inputs.get(1).date1 = Date.newInstance(1990, 1, 1);

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// SOQL passes every row for a blank bound, even a blank field, so the query reads them all:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		String mergedQuery = spy.queries?.get(0)?.toString();
		InvocableSoqlTest.assertEndsWith(mergedQuery, 'WHERE Id != null');
		Assert.areEqual(new List<SObject>{ contacts?.get(1) }, outputs?.get(0)?.records, 'Wrong 1st output');
		Assert.areEqual(new List<SObject>{ contacts?.get(1) }, outputs?.get(1)?.records, 'Wrong 2nd output');
		Assert.areEqual(new List<SObject>{ contacts?.get(0) }, outputs?.get(2)?.records, 'Wrong blank bound output');
	}

	@IsTest
	private static void shouldKeepMatchingInterviewsThatStillNeedRows() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		accounts.get(0).NumberOfEmployees = 2001;
		accounts.get(1).NumberOfEmployees = 1992;
		accounts.get(2).NumberOfEmployees = 2005;
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('NumberOfEmployees', 'GREATER_THAN', 'number1');
		query?.setRowLimit(2);
		List<InvocableSoql.Input> inputs = query?.toInputs(3);
		inputs.get(0).number1 = 2000;
		inputs.get(1).number1 = 1995;
		inputs.get(2).number1 = 1990;

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// The loosest interview fills on the 2nd row, and the others still get the 3rd:
		Assert.areEqual(1990, spy.queries?.get(0)?.binds?.get('bind0'), 'Wrong merged bound');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Gamma' }, outputs?.get(0), 'Wrong 1st');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Gamma' }, outputs?.get(1), 'Wrong 2nd');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Beta' }, outputs?.get(2), 'Wrong 3rd');
	}

	@IsTest
	private static void shouldMergeNumberRanges() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		accounts.get(0).NumberOfEmployees = 10;
		accounts.get(1).NumberOfEmployees = 20;
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('Account')
			?.addSlotCondition('NumberOfEmployees', 'LESS_OR_EQUAL', 'number1')
			?.toInputs(2);
		inputs.get(0).number1 = 15;
		inputs.get(1).number1 = 20;

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Less Than Or Equal reads below the highest bound:
		Assert.areEqual(20, spy.queries?.get(0)?.binds?.get('bind0'), 'Wrong merged number');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st number');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme', 'Beta' }, outputs?.get(1), 'Wrong 2nd number');
	}

	@IsTest
	private static void shouldMergeTimeRanges() {
		Time earlyStartTime = Time.newInstance(8, 0, 0, 0);
		Time lateStartTime = Time.newInstance(10, 0, 0, 0);
		List<BusinessHours> schedules = new List<BusinessHours>{
			new BusinessHours(Name = 'Early', MondayStartTime = earlyStartTime),
			new BusinessHours(Name = 'Late', MondayStartTime = lateStartTime)
		};
		InvocableSoqlTest.mockRows(schedules);
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('BusinessHours')
			?.addSlotCondition('MondayStartTime', 'LESS_THAN', 'time1')
			?.toInputs(2);
		inputs.get(0).time1 = Time.newInstance(9, 0, 0, 0);
		inputs.get(1).time1 = Time.newInstance(11, 0, 0, 0);

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(new List<SObject>{ schedules?.get(0) }, outputs?.get(0)?.records, 'Wrong 1st time');
		Assert.areEqual(schedules, outputs?.get(1)?.records, 'Wrong 2nd time');
	}

	@IsTest
	private static void shouldMergeDateTimeRangesWithoutMilliseconds() {
		// SOQL drops a bound's milliseconds, so `>= 12:00:00.500` matches 12:00:00:
		DateTime noon = DateTime.newInstanceGmt(2020, 1, 1, 12, 0, 0);
		DateTime beforeNoon = noon?.addSeconds(-1);
		DateTime halfSecondPastNoon = DateTime.newInstance(noon?.getTime() + 500);
		Id noonId = MockRecord.initRecordId(Contact.SObjectType);
		Id beforeNoonId = MockRecord.initRecordId(Contact.SObjectType);
		List<Contact> contacts = new List<Contact>{
			new Contact(Id = noonId, EmailBouncedDate = noon),
			new Contact(Id = beforeNoonId, EmailBouncedDate = beforeNoon)
		};
		InvocableSoqlTest.mockRows(contacts);
		List<InvocableSoql.Input> inputs = new InvocableSoqlTest.QueryBuilder('Contact')
			?.addSlotCondition('EmailBouncedDate', 'GREATER_OR_EQUAL', 'dateTime1')
			?.toInputs(2);
		inputs.get(0).dateTime1 = beforeNoon;
		inputs.get(1).dateTime1 = halfSecondPastNoon;

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(contacts, outputs?.get(0)?.records, 'Wrong 1st date/time');
		Assert.areEqual(
			new List<SObject>{ contacts?.get(0) },
			outputs?.get(1)?.records,
			'Kept milliseconds SOQL drops'
		);
	}

	@IsTest
	private static void shouldMergeRangesWithEquals() {
		List<Id> accountIds = InvocableSoqlTest.initAccountIds(2);
		Date oldBirthdate = Date.newInstance(1990, 1, 1);
		Date newBirthdate = Date.newInstance(2000, 1, 1);
		List<Contact> contacts = new List<Contact>{
			new Contact(AccountId = accountIds?.get(0), Birthdate = oldBirthdate, LastName = 'Old'),
			new Contact(AccountId = accountIds?.get(0), Birthdate = newBirthdate, LastName = 'New'),
			new Contact(AccountId = accountIds?.get(1), Birthdate = oldBirthdate, LastName = 'Other')
		};
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(contacts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('LastName');
		query?.addSlotCondition('AccountId', 'EQUALS', 'text1');
		query?.addSlotCondition('Birthdate', 'LESS_THAN', 'date1');
		InvocableSoql.Input firstInput = query?.toTextInput(accountIds?.get(0));
		firstInput.date1 = Date.newInstance(1995, 1, 1);
		InvocableSoql.Input secondInput = query?.toTextInput(accountIds?.get(1));
		secondInput.date1 = Date.newInstance(2005, 1, 1);
		InvocableSoql.Input blankInput = query?.toTextInput(accountIds?.get(0));
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ firstInput, secondInput, blankInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// A blank bound passes every row, so the query leaves the range to Apex:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		String mergedQuery = spy.queries?.get(0)?.toString();
		InvocableSoqlTest.assertEndsWith(mergedQuery, 'WHERE AccountId = :bind0 AND Id != null');
		Assert.areEqual(new List<SObject>{ contacts?.get(0) }, outputs?.get(0)?.records, 'Wrong 1st output');
		Assert.areEqual(new List<SObject>{ contacts?.get(2) }, outputs?.get(1)?.records, 'Wrong 2nd output');
		Assert.areEqual(
			new List<SObject>{ contacts?.get(0), contacts?.get(1) },
			outputs?.get(2)?.records,
			'Wrong blank output'
		);
	}

	@IsTest
	private static void shouldTreatRangesOnBlankFieldsAsUnknown() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		accounts.get(0).NumberOfEmployees = 10;
		accounts.get(1).NumberOfEmployees = 1;
		InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		query?.addCondition('NumberOfEmployees', 'GREATER_THAN', '5');
		query?.addCondition('Site', 'EQUALS', 'Nowhere');
		query?.addCondition('Site', 'NOT_EQUALS', 'Nowhere');
		query?.setConditionLogic('1 OR NOT ((2 OR 3) AND 4)');
		List<InvocableSoql.Input> inputs = query?.toTextInputs(new List<String>{ 'Acme', 'Zeta' });

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// Like SOQL, a range on a blank field is neither true nor false, so even NOT of it fails, ex: for Gamma:
		List<String> firstNames = InvocableSoqlTest.getNames(outputs?.get(0));
		List<String> secondNames = InvocableSoqlTest.getNames(outputs?.get(1));
		Assert.areEqual(new List<String>{ 'Acme', 'Beta' }, firstNames, 'Wrong 1st output');
		Assert.areEqual(new List<String>{ 'Beta' }, secondNames, 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldBindMergedRangesAsTheirFieldsType() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		// Real queries, since only the database rejects a bind of the wrong type, ex: a Decimal for an Integer field
		DatabaseLayer.useRealSoql();
		List<Account> accounts = new List<Account>{
			new Account(Name = 'Range', NumberOfEmployees = 10),
			new Account(Name = 'Range', NumberOfEmployees = 20)
		};
		insert as system accounts;
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('NumberOfEmployees');
		query?.addCondition('Name', 'EQUALS', 'Range');
		query?.addSlotCondition('NumberOfEmployees', 'GREATER_OR_EQUAL', 'number1');
		query?.addSlotCondition('CreatedDate', 'LESS_THAN', 'dateTime1');
		query?.addOrderBy('NumberOfEmployees', null, null);
		List<InvocableSoql.Input> inputs = query?.toInputs(2);
		inputs.get(0).number1 = 15;
		inputs.get(0).dateTime1 = DateTime.now()?.addDays(15);
		inputs.get(0).accessLevel = 'SYSTEM_MODE';
		inputs.get(1).number1 = 5;
		inputs.get(1).dateTime1 = DateTime.now()?.addDays(5);
		inputs.get(1).accessLevel = 'SYSTEM_MODE';

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Integer numQueries = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(1, numQueries, 'Did not merge the interviews');
		Assert.areEqual(1, outputs?.get(0)?.records?.size(), 'Wrong 1st output: ' + outputs?.get(0)?.records);
		Assert.areEqual(2, outputs?.get(1)?.records?.size(), 'Wrong 2nd output: ' + outputs?.get(1)?.records);
	}

	@IsTest
	private static void shouldMergeNullValues() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('East'),
			query?.toTextInput('West'),
			query?.toInput()
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		// SOQL's IN matches a null to blank fields, as `= null` does, and the split keys blanks together:
		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		List<Object> boundSites = (List<Object>) spy.queries?.get(0)?.binds?.get('bind0');
		Set<Object> queriedSites = new Set<Object>(boundSites);
		Assert.areEqual(new Set<Object>{ 'East', 'West', null }, queriedSites, 'Wrong merged values');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(2), 'Wrong 3rd output');
		InvocableSoqlTest.assertEndsWith(outputs?.get(2)?.queryString, 'WHERE Site = null');
	}

	@IsTest
	private static void shouldMergeEmptyTextAsBlank() {
		// SOQL matches '' to null, so '' merges with other values, as a blank
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('East'),
			query?.toTextInput('West'),
			query?.toTextInput('')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta' }, outputs?.get(1), 'Wrong 2nd output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Gamma' }, outputs?.get(2), 'Wrong 3rd output');
	}

	@IsTest
	private static void shouldMergeCollectionsWithEmptyText() {
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockAccounts();
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'IN', 'textCollection1');
		InvocableSoql.Input firstInput = query?.toInput();
		firstInput.textCollection1 = new List<String>{ 'East' };
		InvocableSoql.Input secondInput = query?.toInput();
		secondInput.textCollection1 = new List<String>{ 'West', '' };
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ firstInput, secondInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Acme' }, outputs?.get(0), 'Wrong 1st output');
		InvocableSoqlTest.assertNames(new List<String>{ 'Beta', 'Gamma' }, outputs?.get(1), 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMatchNumbersRegardlessOfScale() {
		// A percent, not a currency, since multi-currency orgs don't merge currency conditions
		List<Opportunity> opportunities = new List<Opportunity>{
			new Opportunity(Name = 'Hundred', Probability = 100),
			new Opportunity(Name = 'Two Hundred', Probability = 200.5)
		};
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(opportunities);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Opportunity')?.addField('Name');
		query?.addSlotCondition('Probability', 'EQUALS', 'number1');
		InvocableSoql.Input firstInput = query?.toInput();
		firstInput.number1 = 100.00;
		InvocableSoql.Input secondInput = query?.toInput();
		secondInput.number1 = 200.50;
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ firstInput, secondInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertNames(new List<String>{ 'Hundred' }, outputs?.get(0), 'Wrong 1st');
		InvocableSoqlTest.assertNames(new List<String>{ 'Two Hundred' }, outputs?.get(1), 'Wrong 2nd');
	}

	@IsTest
	private static void shouldMatchFifteenCharacterIds() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Id', 'EQUALS', 'text1');
		String shortId = String.valueOf(accounts?.get(0)?.Id)?.left(15);
		String longId = String.valueOf(accounts?.get(1)?.Id);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput(shortId),
			query?.toTextInput(longId)
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.areEqual(accounts?.get(0)?.Id, outputs?.get(0)?.record?.Id, 'Wrong 1st output');
		Assert.areEqual(accounts?.get(1)?.Id, outputs?.get(1)?.record?.Id, 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldMatchFifteenCharacterIdsInCollections() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(accounts);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Id', 'IN', 'textCollection1');
		String shortId = String.valueOf(accounts?.get(0)?.Id)?.left(15);
		InvocableSoql.Input shortIdInput = query?.toInput();
		shortIdInput.textCollection1 = new List<String>{ shortId };
		InvocableSoql.Input longIdInput = query?.toInput();
		longIdInput.textCollection1 = new List<String>{ accounts?.get(1)?.Id };
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ shortIdInput, longIdInput };

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, spy.queries?.size(), 'Wrong # of queries');
		Assert.areEqual(accounts?.get(0)?.Id, outputs?.get(0)?.record?.Id, 'Wrong output for a 15-character ID');
		Assert.areEqual(accounts?.get(1)?.Id, outputs?.get(1)?.record?.Id, 'Wrong output for an 18-character ID');
	}

	@IsTest
	private static void shouldRejectInvalidIdsInCollections() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account');
		query?.addSlotCondition('Id', 'IN', 'textCollection1');
		InvocableSoql.Input input = query?.toInput();
		input.textCollection1 = new List<String>{ 'not-an-id' };

		Test.startTest();
		Exception caughtError = InvocableSoqlTest.captureError(input);
		Test.stopTest();

		Assert.isInstanceOfType(caughtError, StringException.class, 'Wrong error: ' + caughtError);
	}

	@IsTest
	private static void shouldKeepQueryOrderWhenSplitting() {
		List<SObject> rows = new List<SObject>{
			InvocableSoqlTest.initAccount('A2', 'East'),
			InvocableSoqlTest.initAccount('A3', 'West'),
			InvocableSoqlTest.initAccount('A1', 'East')
		};
		InvocableSoqlTest.mockRows(rows);
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		query?.addOrderBy('Name', 'DESCENDING', null);
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			query?.toTextInput('East'),
			query?.toTextInput('West')
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		List<String> firstNames = InvocableSoqlTest.getNames(outputs?.get(0));
		List<String> secondNames = InvocableSoqlTest.getNames(outputs?.get(1));
		Assert.areEqual(new List<String>{ 'A2', 'A1' }, firstNames, 'Wrong order');
		Assert.areEqual(new List<String>{ 'A3' }, secondNames, 'Wrong 2nd output');
	}

	@IsTest
	private static void shouldRunEachDefinitionAndAccessLevelSeparately() {
		DatabaseLayerTestUtils.mockParameter('InvocableSoqlSystemMode', 'true');
		InvocableSoqlTest.QuerySpy spy = InvocableSoqlTest.mockRows(new List<SObject>{});
		InvocableSoqlTest.QueryBuilder nameQuery = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Name', 'EQUALS', 'text1');
		InvocableSoqlTest.QueryBuilder siteQuery = new InvocableSoqlTest.QueryBuilder('Account')
			?.addField('Name')
			?.addSlotCondition('Site', 'EQUALS', 'text1');
		InvocableSoql.Input systemModeInput = nameQuery?.toTextInput('Beta');
		systemModeInput.accessLevel = 'SYSTEM_MODE';
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{
			nameQuery?.toTextInput('Acme'),
			siteQuery?.toTextInput('West'),
			systemModeInput
		};

		Test.startTest();
		List<InvocableSoql.Output> outputs = InvocableSoql.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(3, spy.queries?.size(), 'Wrong # of queries');
		InvocableSoqlTest.assertEndsWith(outputs?.get(0)?.queryString, 'WHERE Name = \'Acme\'');
		InvocableSoqlTest.assertEndsWith(outputs?.get(1)?.queryString, 'WHERE Site = \'West\'');
		InvocableSoqlTest.assertEndsWith(outputs?.get(2)?.queryString, 'WHERE Name = \'Beta\'');
	}

	@IsTest
	private static void shouldKeyTextWithoutCase() {
		InvocableSoql.ValueComparer comparer = new InvocableSoql.ValueComparer(false);

		Test.startTest();
		String key = comparer?.toKey('ABC');
		Test.stopTest();

		Assert.areEqual('abc', key, 'Wrong case-insensitive key');
	}

	@IsTest
	private static void shouldCompareCaseSensitiveFieldsExactly() {
		InvocableSoql.ValueComparer comparer = new InvocableSoql.ValueComparer(true);

		Test.startTest();
		String key = comparer?.toKey('ABC');
		Test.stopTest();

		Assert.areEqual('ABC', key, 'Wrong case-sensitive key');
	}

	@IsTest
	private static void shouldMatchLikePatternsWithoutCase() {
		InvocableSoql.ValueComparer comparer = new InvocableSoql.ValueComparer(false);
		String candidateKey = comparer?.toKey('xABC');
		InvocableSoql.LikePattern pattern = new InvocableSoql.LikePattern('%bc');

		Test.startTest();
		Boolean isMatch = pattern?.matches(candidateKey);
		Test.stopTest();

		// SOQL's LIKE ignores case, even on case-sensitive fields:
		Assert.isTrue(isMatch, 'Pattern did not ignore case');
	}

	@IsTest
	private static void shouldIndexLikePatternsByLength() {
		InvocableSoql.LikePatternIndex patternIndex = InvocableSoqlTest.initPatternIndex(
			new List<String>{ 'acme%', 'ac%', '%corp', '%me co%', '%o%', 'acme corp', '%', 'corp%' }
		);

		Test.startTest();
		Set<Integer> positions = patternIndex?.match('acme corp');
		Test.stopTest();

		Assert.areEqual(new Set<Integer>{ 0, 1, 2, 3, 4, 5, 6 }, positions, 'Wrong matches for a long value');
	}

	@IsTest
	private static void shouldSkipPatternsLongerThanTheValue() {
		InvocableSoql.LikePatternIndex patternIndex = InvocableSoqlTest.initPatternIndex(
			new List<String>{ 'acme%', 'ac%', '%corp', '%me co%', '%o%', 'acme corp', '%', 'corp%' }
		);

		Test.startTest();
		Set<Integer> positions = patternIndex?.match('ac');
		Test.stopTest();

		Assert.areEqual(new Set<Integer>{ 1, 6 }, positions, 'Wrong matches for a short value');
	}

	@IsTest
	private static void shouldMatchNoSimplePatternsForABlankValue() {
		InvocableSoql.LikePatternIndex patternIndex = InvocableSoqlTest.initPatternIndex(
			new List<String>{ 'acme%', 'ac%', '%corp', '%me co%', '%o%', 'acme corp', '%', 'corp%' }
		);

		Test.startTest();
		Set<Integer> positions = patternIndex?.match(null);
		Test.stopTest();

		Assert.isTrue(positions?.isEmpty(), 'Matched a blank value: ' + positions);
	}

	@IsTest
	private static void shouldMatchContainsPatternsBySubstring() {
		// Enough Contains patterns that looking up a short value's substrings beats testing each one:
		List<String> containsPatterns = new List<String>{ '%a%', '%b%', '%c%' };
		InvocableSoql.LikePatternIndex patternIndex = InvocableSoqlTest.initPatternIndex(containsPatterns);

		Test.startTest();
		Set<Integer> positions = patternIndex?.match('ba');
		Test.stopTest();

		Assert.areEqual(new Set<Integer>{ 0, 1 }, positions, 'Wrong matches by substring');
	}

	@IsTest
	private static void shouldReadAnEscapedBackslashBeforeATrailingWildcard() {
		Test.startTest();
		// `Back\\%` is the text `Back\`, then a wildcard:
		InvocableSoql.LikePattern pattern = new InvocableSoql.LikePattern('Back\\\\%');
		Test.stopTest();

		Boolean isMatch = pattern?.matches('back\\slash ltd');
		Assert.isTrue(isMatch, 'Escaped backslash hid the trailing wildcard');
	}

	@IsTest
	private static void shouldReadAnEscapedWildcardLiterally() {
		Test.startTest();
		// `Back\%` is the text `Back%`:
		InvocableSoql.LikePattern pattern = new InvocableSoql.LikePattern('Back\\%');
		Test.stopTest();

		Boolean isLiteralMatch = pattern?.matches('back%');
		Boolean isWildcardMatch = pattern?.matches('back%s');
		Assert.isTrue(isLiteralMatch, 'Escaped % did not match itself');
		Assert.isFalse(isWildcardMatch, 'Escaped % matched as a wildcard');
	}

	// **** HELPER **** //
	/**
	 * @description Mints account IDs, for records that only need to point at an account
	 * @param count The number of IDs
	 * @return The IDs
	 */
	private static List<Id> initAccountIds(Integer count) {
		List<Id> accountIds = new List<Id>{};
		for (Integer index = 0; index < count; index++) {
			Id accountId = MockRecord.initRecordId(Account.SObjectType);
			accountIds?.add(accountId);
		}
		return accountIds;
	}

	/**
	 * @description Builds accounts whose names test case, accents, and the characters LIKE escapes
	 * @return The accounts, without sites
	 */
	private static List<Account> initTextAccounts() {
		List<Account> accounts = new List<Account>{};
		List<String> names = new List<String>{
			'Acme Corp',
			'ACME CORP',
			'Acme Corporation',
			'Café Noir',
			'CAFÉ NOIR',
			'O\'Brien & Sons',
			'50% Off_Co',
			'50% Offer',
			'Back\\slash Ltd',
			'Zeta',
			'zeta labs'
		};
		for (String name : names) {
			Account account = InvocableSoqlTest.initAccount(name, null);
			accounts?.add(account);
		}
		return accounts;
	}

	/**
	 * @description Builds an account with a mock ID
	 * @param name The account's name
	 * @param site The account's site, or null
	 * @return The account
	 */
	private static Account initAccount(String name, String site) {
		Id accountId = MockRecord.initRecordId(Account.SObjectType);
		return new Account(Id = accountId, Name = name, Site = site);
	}

	/**
	 * @description Builds three accounts: Acme in East, Beta in West, and Gamma with no site
	 * @return The accounts, in that order
	 */
	private static List<Account> initAccounts() {
		Account acme = InvocableSoqlTest.initAccount('Acme', 'East');
		Account beta = InvocableSoqlTest.initAccount('Beta', 'West');
		Account gamma = InvocableSoqlTest.initAccount('Gamma', null);
		return new List<Account>{ acme, beta, gamma };
	}

	/**
	 * @description Lists an object's field options, as the editor gets them
	 * @param objectApiName The object, ex: "Contact"
	 * @return Each option, by its field's API name
	 */
	private static Map<String, InvocableSoql.FieldOption> indexFields(String objectApiName) {
		Map<String, InvocableSoql.FieldOption> fieldsByName = new Map<String, InvocableSoql.FieldOption>{};
		List<InvocableSoql.FieldOption> options = InvocableSoql.getFields(objectApiName);
		for (InvocableSoql.FieldOption option : options) {
			fieldsByName?.put(option?.apiName, option);
		}
		return fieldsByName;
	}

	/**
	 * @description Lists the queryable objects, as the editor gets them
	 * @return Each option, by its object's API name
	 */
	private static Map<String, InvocableSoql.ObjectOption> indexObjects() {
		Map<String, InvocableSoql.ObjectOption> objectsByName = new Map<String, InvocableSoql.ObjectOption>{};
		List<InvocableSoql.ObjectOption> options = InvocableSoql.getObjects();
		for (InvocableSoql.ObjectOption option : options) {
			objectsByName?.put(option?.apiName, option);
		}
		return objectsByName;
	}

	/**
	 * @description Indexes LIKE patterns, each at its position in the list
	 * @param patterns The patterns, as bound
	 * @return The index
	 */
	private static InvocableSoql.LikePatternIndex initPatternIndex(List<String> patterns) {
		InvocableSoql.LikePatternIndex patternIndex = new InvocableSoql.LikePatternIndex();
		for (Integer position = 0; position < patterns?.size(); position++) {
			InvocableSoql.LikePattern pattern = new InvocableSoql.LikePattern(patterns?.get(position));
			patternIndex?.add(pattern, position);
		}
		return patternIndex;
	}

	/**
	 * @description Lists an output's record names, in order
	 * @param output An output whose records have a Name
	 * @return The names
	 */
	private static List<String> getNames(InvocableSoql.Output output) {
		List<String> names = new List<String>{};
		for (SObject record : output?.records) {
			String name = (String) record?.get('Name');
			names?.add(name);
		}
		return names;
	}

	/**
	 * @description Asserts an output's record names, in order
	 * @param expected The names
	 * @param output The output
	 * @param message The failure message
	 */
	private static void assertNames(List<String> expected, InvocableSoql.Output output, String message) {
		List<String> names = InvocableSoqlTest.getNames(output);
		Assert.areEqual(expected, names, message);
	}

	/**
	 * @description Asserts each output's record names, by the title its input passed in text1
	 * @param expectedNamesByTitle Each title's names, in order; a title not in the map expects none
	 * @param inputs One input per interview
	 * @param outputs One output per input
	 */
	private static void assertNamesByTitle(
		Map<String, List<String>> expectedNamesByTitle,
		List<InvocableSoql.Input> inputs,
		List<InvocableSoql.Output> outputs
	) {
		for (Integer index = 0; index < inputs?.size(); index++) {
			InvocableSoqlTest.assertNamesForTitle(expectedNamesByTitle, inputs?.get(index), outputs?.get(index));
		}
	}

	/**
	 * @description Asserts one interview's record names, by the title its input passed in text1
	 * @param expectedNamesByTitle Each title's names, in order; a title not in the map expects none
	 * @param input The interview's input
	 * @param output The interview's output
	 */
	private static void assertNamesForTitle(
		Map<String, List<String>> expectedNamesByTitle,
		InvocableSoql.Input input,
		InvocableSoql.Output output
	) {
		String title = input?.text1;
		List<String> expected = expectedNamesByTitle?.get(title) ?? new List<String>{};
		InvocableSoqlTest.assertNames(expected, output, 'Wrong output for title ' + title);
	}

	/**
	 * @description Asserts text ends with a suffix, showing the text when it doesn't
	 * @param text The text, ex: a query string
	 * @param suffix The suffix
	 */
	private static void assertEndsWith(String text, String suffix) {
		Boolean isMatch = text?.endsWith(suffix) == true;
		Assert.isTrue(isMatch, 'Does not end with ' + suffix + ': ' + text);
	}

	/**
	 * @description Asserts text contains a part, showing the text when it doesn't
	 * @param text The text, ex: a query string
	 * @param part The part
	 */
	private static void assertContains(String text, String part) {
		Boolean isMatch = text?.contains(part) == true;
		Assert.isTrue(isMatch, 'Does not contain ' + part + ': ' + text);
	}

	/**
	 * @description Runs the action for one interview
	 * @param input The interview's input
	 * @return The interview's output
	 */
	private static InvocableSoql.Output invoke(InvocableSoql.Input input) {
		List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{ input };
		return InvocableSoql.invoke(inputs)?.get(0);
	}

	/**
	 * @description Runs the action for one interview, for tests that expect it to fail
	 * @param input The interview's input
	 * @return The error, or null
	 */
	private static Exception captureError(InvocableSoql.Input input) {
		Exception caughtError;
		try {
			InvocableSoqlTest.invoke(input);
		} catch (Exception error) {
			caughtError = error;
		}
		return caughtError;
	}

	/**
	 * @description Runs the action once per input, so one input's error doesn't stop the rest
	 * @param inputs The inputs, each expected to fail on its own
	 * @return Each input's error, or null, in input order
	 */
	private static List<Exception> captureErrors(List<InvocableSoql.Input> inputs) {
		List<Exception> errors = new List<Exception>{};
		for (InvocableSoql.Input input : inputs) {
			Exception caughtError = InvocableSoqlTest.captureError(input);
			errors?.add(caughtError);
		}
		return errors;
	}

	/**
	 * @description Counts the inputs the action rejected as invalid, for a test to compare to its input count
	 * @param errors Each input's error, or null, in input order
	 * @return The number of `IllegalArgumentException`s
	 */
	private static Integer countRejected(List<Exception> errors) {
		Integer numRejected = 0;
		for (Exception error : errors) {
			numRejected += error instanceof IllegalArgumentException ? 1 : 0;
		}
		return numRejected;
	}

	/**
	 * @description Runs one condition on Account.Name
	 * @param operator The operator, ex: "CONTAINS"
	 * @param value The value, as the editor saves it
	 * @return The interview's output
	 */
	private static InvocableSoql.Output invokeOnName(String operator, String value) {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Account')?.addField('Name');
		return query?.addCondition('Name', operator, value)?.invoke();
	}

	/**
	 * @description Builds two interviews that look for the hidden task, one in each access level
	 * @return A SYSTEM_MODE input, then a USER_MODE input
	 */
	private static List<InvocableSoql.Input> initHiddenTaskInputs() {
		InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Task');
		query?.addCondition('Subject', 'EQUALS', 'Hidden');
		InvocableSoql.Input systemModeInput = query?.toInput();
		systemModeInput.accessLevel = 'SYSTEM_MODE';
		InvocableSoql.Input userModeInput = query?.toInput();
		return new List<InvocableSoql.Input>{ systemModeInput, userModeInput };
	}

	/**
	 * @description Runs the action as another user, whose sharing applies
	 * @param viewer The user to run as
	 * @param inputs One input per interview
	 * @return One output per input
	 */
	private static List<InvocableSoql.Output> invokeAs(User viewer, List<InvocableSoql.Input> inputs) {
		List<InvocableSoql.Output> outputs;
		System.runAs(viewer) {
			outputs = InvocableSoql.invoke(inputs);
		}
		return outputs;
	}

	/**
	 * @description Answers every query with the rows
	 * @param rows The rows, in the order the database would return them
	 * @return The spy, which records each query
	 */
	private static InvocableSoqlTest.QuerySpy mockRows(List<SObject> rows) {
		InvocableSoqlTest.QuerySpy spy = new InvocableSoqlTest.QuerySpy(rows);
		MockSoql.setGlobalMock(spy);
		return spy;
	}

	/**
	 * @description Answers every query with the accounts from `initAccounts`
	 * @return The spy, which records each query
	 */
	private static InvocableSoqlTest.QuerySpy mockAccounts() {
		List<Account> accounts = InvocableSoqlTest.initAccounts();
		return InvocableSoqlTest.mockRows(accounts);
	}

	/** @description Builds a query definition as the action's editor saves it, and the inputs Flow passes for it */
	private class QueryBuilder {
		/** @description The definition being built */
		private InvocableSoql.Query query;

		/**
		 * @description Starts a query that selects only Id, with no conditions
		 * @param objectApiName The object to query, ex: "Account"
		 */
		private QueryBuilder(String objectApiName) {
			this.query = new InvocableSoql.Query();
			this.query.conditions = new List<InvocableSoql.Condition>{};
			this.query.objectApiName = objectApiName;
		}

		/**
		 * @description Wraps an existing definition
		 * @param query The definition to build on
		 */
		private QueryBuilder(InvocableSoql.Query query) {
			this.query = query;
		}

		/**
		 * @description Adds a field to select
		 * @param field The field, ex: "Account.Name", or "Account.*" for every field of the account
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder addField(String field) {
			this.query.fields = this.query.fields ?? new List<String>{};
			this.query.fields?.add(field);
			return this;
		}

		/**
		 * @description Adds a condition on a value the definition holds as text
		 * @param field The field, ex: "Account.Name"
		 * @param operator The operator, ex: "EQUALS"
		 * @param value The value, as the editor saves it
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder addCondition(String field, String operator, String value) {
			InvocableSoql.Condition condition = this.initCondition(field, operator);
			condition.value = value;
			return this;
		}

		/**
		 * @description Adds a condition on a slot's value, ex: a flow resource
		 * @param field The field, ex: "Account.Name"
		 * @param operator The operator, ex: "EQUALS"
		 * @param slot The slot, ex: "text1"
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder addSlotCondition(String field, String operator, String slot) {
			InvocableSoql.Condition condition = this.initCondition(field, operator);
			condition.slot = slot;
			return this;
		}

		/**
		 * @description Adds a condition on values the definition holds, ex: for IN or INCLUDES
		 * @param field The field, ex: "Name"
		 * @param operator The operator, ex: "IN"
		 * @param values The values, as the editor saves them
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder addValuesCondition(String field, String operator, List<String> values) {
			InvocableSoql.Condition condition = this.initCondition(field, operator);
			condition.values = values;
			return this;
		}

		/**
		 * @description Adds a condition on a date literal
		 * @param field The field, ex: "CreatedDate"
		 * @param operator The operator, ex: "GREATER_THAN"
		 * @param dateLiteral The literal, ex: "LAST_N_DAYS:30"
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder addDateLiteralCondition(
			String field,
			String operator,
			String dateLiteral
		) {
			InvocableSoql.Condition condition = this.initCondition(field, operator);
			condition.dateLiteral = dateLiteral;
			return this;
		}

		/**
		 * @description Adds an ORDER BY field
		 * @param field The field, ex: "Name"
		 * @param direction ASCENDING or DESCENDING; blank is ASCENDING
		 * @param nullOrder NULLS_FIRST or NULLS_LAST; blank is NULLS_FIRST
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder addOrderBy(String field, String direction, String nullOrder) {
			InvocableSoql.SortOrder sortOrder = new InvocableSoql.SortOrder();
			sortOrder.direction = direction;
			sortOrder.field = field;
			sortOrder.nullOrder = nullOrder;
			this.query.orderBy = this.query.orderBy ?? new List<InvocableSoql.SortOrder>{};
			this.query.orderBy?.add(sortOrder);
			return this;
		}

		/**
		 * @description Sets the condition logic
		 * @param conditionLogic AND, OR, or custom, ex: "1 OR (2 AND 3)"
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder setConditionLogic(String conditionLogic) {
			this.query.conditionLogic = conditionLogic;
			return this;
		}

		/**
		 * @description Sets LIMIT
		 * @param rowLimit The limit
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder setRowLimit(Integer rowLimit) {
			this.query.rowLimit = rowLimit;
			return this;
		}

		/**
		 * @description Sets OFFSET
		 * @param rowOffset The offset
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder setRowOffset(Integer rowOffset) {
			this.query.rowOffset = rowOffset;
			return this;
		}

		/**
		 * @description Sets ALL ROWS or FOR UPDATE
		 * @param usage A `Soql.Usage` name, ex: "ALL_ROWS"
		 * @return This builder
		 */
		private InvocableSoqlTest.QueryBuilder setUsage(String usage) {
			this.query.usage = usage;
			return this;
		}

		/**
		 * @description Copies the query, so a test can change the copy alone
		 * @return A builder for the copy
		 */
		private InvocableSoqlTest.QueryBuilder copy() {
			String definition = this.toDefinition();
			Type queryType = InvocableSoql.Query.class;
			InvocableSoql.Query copied = (InvocableSoql.Query) JSON.deserialize(definition, queryType);
			return new InvocableSoqlTest.QueryBuilder(copied);
		}

		/**
		 * @description Runs the query for one interview, with no slot values
		 * @return The interview's output
		 */
		private InvocableSoql.Output invoke() {
			InvocableSoql.Input input = this.toInput();
			return InvocableSoqlTest.invoke(input);
		}

		/**
		 * @description Runs the query for one interview, with no slot values, for tests that expect it to fail
		 * @return The error, or null
		 */
		private Exception captureError() {
			InvocableSoql.Input input = this.toInput();
			return InvocableSoqlTest.captureError(input);
		}

		/**
		 * @description Builds an interview's input, with no slot values
		 * @return The input
		 */
		private InvocableSoql.Input toInput() {
			InvocableSoql.Input input = new InvocableSoql.Input();
			input.queryDefinition = this.toDefinition();
			return input;
		}

		/**
		 * @description Builds inputs for several interviews, for tests that set each one's slots
		 * @param count The number of interviews
		 * @return The inputs
		 */
		private List<InvocableSoql.Input> toInputs(Integer count) {
			List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{};
			for (Integer index = 0; index < count; index++) {
				InvocableSoql.Input input = this.toInput();
				inputs?.add(input);
			}
			return inputs;
		}

		/**
		 * @description Builds an interview's input, with a text slot set
		 * @param text1 The interview's value for text1
		 * @return The input
		 */
		private InvocableSoql.Input toTextInput(String text1) {
			return this.toTextInput(text1, null);
		}

		/**
		 * @description Builds an interview's input, with two text slots set
		 * @param text1 The interview's value for text1
		 * @param text2 The interview's value for text2
		 * @return The input
		 */
		private InvocableSoql.Input toTextInput(String text1, String text2) {
			InvocableSoql.Input input = this.toInput();
			input.text1 = text1;
			input.text2 = text2;
			return input;
		}

		/**
		 * @description Builds one input per text, ex: a bulk run of interviews that each pass a name
		 * @param texts Each interview's value for text1
		 * @return The inputs
		 */
		private List<InvocableSoql.Input> toTextInputs(List<String> texts) {
			return this.toTextInputs(texts, texts?.size());
		}

		/**
		 * @description Builds inputs that cycle through texts, ex: a trigger batch of 200 interviews
		 * @param texts The values for text1, repeated in order
		 * @param count The number of interviews
		 * @return The inputs
		 */
		private List<InvocableSoql.Input> toTextInputs(List<String> texts, Integer count) {
			List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{};
			for (Integer index = 0; index < count; index++) {
				InvocableSoql.Input input = this.toCycledTextInput(texts, index);
				inputs?.add(input);
			}
			return inputs;
		}

		/**
		 * @description Builds the input at a position in a cycle through texts
		 * @param texts The values for text1, repeated in order
		 * @param index The interview's position in the run
		 * @return The input
		 */
		private InvocableSoql.Input toCycledTextInput(List<String> texts, Integer index) {
			Integer position = Math.mod(index, texts?.size());
			String text = texts?.get(position);
			return this.toTextInput(text);
		}

		/**
		 * @description Adds a condition, for the caller to give its value
		 * @param field The field
		 * @param operator The operator
		 * @return The condition
		 */
		private InvocableSoql.Condition initCondition(String field, String operator) {
			InvocableSoql.Condition condition = new InvocableSoql.Condition();
			condition.field = field;
			condition.operator = operator;
			this.query.conditions?.add(condition);
			return condition;
		}

		/**
		 * @description Serializes the query, as the editor saves it
		 * @return The definition, as JSON
		 */
		private String toDefinition() {
			return JSON.serialize(this.query);
		}
	}

	/**
	 * @description A record-triggered flow on Contact that gets each contact's siblings, a common bulk run
	 * Flow's trigger batch size of contacts, spread across accounts, with every tenth contact on none
	 */
	private class TriggerBatch {
		/** @description The batch's contacts, in the order Flow sends them */
		private List<Contact> contacts;
		/** @description Each account's contacts, in batch order, including the blank account's */
		private Map<Id, List<SObject>> contactsByAccountId;

		/**
		 * @description Spreads the contacts across mock accounts
		 * @param accountCount The number of accounts; 0 leaves every contact on none
		 */
		private TriggerBatch(Integer accountCount) {
			this.contacts = this.initContacts(accountCount);
			this.contactsByAccountId = this.groupByAccount();
		}

		/**
		 * @description The query each interview runs, matching contacts on its contact's account
		 * @return The query
		 */
		private InvocableSoqlTest.QueryBuilder initSiblingQuery() {
			InvocableSoqlTest.QueryBuilder query = new InvocableSoqlTest.QueryBuilder('Contact')?.addField('LastName');
			return query?.addSlotCondition('AccountId', 'EQUALS', 'text1');
		}

		/**
		 * @description Each interview passes its record's fields: text1 = {!$Record.AccountId}, text2 = {!$Record.Id}
		 * @param query The query each interview runs
		 * @return One input per contact
		 */
		private List<InvocableSoql.Input> toInputs(InvocableSoqlTest.QueryBuilder query) {
			List<InvocableSoql.Input> inputs = new List<InvocableSoql.Input>{};
			for (Contact contact : this.contacts) {
				InvocableSoql.Input input = query?.toTextInput(contact?.AccountId, contact?.Id);
				inputs?.add(input);
			}
			return inputs;
		}

		/**
		 * @description Each interview also leaves out its own record: `Id != {!$Record.Id}`
		 * @return One input per contact
		 */
		private List<InvocableSoql.Input> toInputsExcludingSelf() {
			InvocableSoqlTest.QueryBuilder query = this.initSiblingQuery();
			query?.addSlotCondition('Id', 'NOT_EQUALS', 'text2');
			return this.toInputs(query);
		}

		/**
		 * @description Asserts each contact got its account's contacts, itself included
		 * @param outputs One output per contact, in batch order
		 */
		private void assertSiblings(List<InvocableSoql.Output> outputs) {
			for (Integer index = 0; index < this.contacts?.size(); index++) {
				List<SObject> siblings = this.findSiblings(index);
				Assert.areEqual(siblings, outputs?.get(index)?.records, 'Wrong output for contact ' + index);
			}
		}

		/**
		 * @description Asserts each contact got its account's first contact, for a query with a limit of 1
		 * @param outputs One output per contact, in batch order
		 */
		private void assertFirstSiblings(List<InvocableSoql.Output> outputs) {
			for (Integer index = 0; index < this.contacts?.size(); index++) {
				List<SObject> firstSibling = this.findFirstSibling(index);
				Assert.areEqual(firstSibling, outputs?.get(index)?.records, 'Wrong output for contact ' + index);
			}
		}

		/**
		 * @description Asserts each contact got its account's other contacts, without itself
		 * @param outputs One output per contact, in batch order
		 */
		private void assertSiblingsExcludingSelf(List<InvocableSoql.Output> outputs) {
			for (Integer index = 0; index < this.contacts?.size(); index++) {
				List<SObject> otherSiblings = this.findOtherSiblings(index);
				Assert.areEqual(otherSiblings, outputs?.get(index)?.records, 'Wrong output for contact ' + index);
			}
		}

		/**
		 * @description Builds the contacts
		 * @param accountCount The number of accounts
		 * @return Flow's trigger batch size of contacts
		 */
		private List<Contact> initContacts(Integer accountCount) {
			List<Id> accountIds = InvocableSoqlTest.initAccountIds(accountCount);
			List<Contact> contacts = new List<Contact>{};
			for (Integer index = 0; index < 200; index++) {
				Contact contact = this.initContact(index, accountIds);
				contacts?.add(contact);
			}
			return contacts;
		}

		/**
		 * @description Builds the contact at a position in the batch, with every tenth contact on no account
		 * @param index The contact's position in the batch
		 * @param accountIds The accounts to spread contacts across, in order
		 * @return The contact
		 */
		private Contact initContact(Integer index, List<Id> accountIds) {
			Id accountId = this.pickAccountId(index, accountIds);
			Id contactId = MockRecord.initRecordId(Contact.SObjectType);
			return new Contact(Id = contactId, AccountId = accountId, LastName = 'Contact ' + index);
		}

		/**
		 * @description Picks the account for the contact at a position, cycling through the accounts
		 * @param index The contact's position in the batch
		 * @param accountIds The accounts to spread contacts across, in order
		 * @return The account's ID, or null for no account
		 */
		private Id pickAccountId(Integer index, List<Id> accountIds) {
			Integer accountCount = accountIds?.size();
			Boolean hasAccount = accountCount > 0 && Math.mod(index, 10) != 9;
			// Math.mod fails on 0 accounts, so only a contact with an account gets a position
			Integer position = hasAccount ? Math.mod(index, accountCount) : null;
			return hasAccount ? accountIds?.get(position) : null;
		}

		/**
		 * @description Groups the contacts by account, in batch order
		 * @return Each account's contacts, including the blank account's
		 */
		private Map<Id, List<SObject>> groupByAccount() {
			Map<Id, List<SObject>> contactsByAccountId = new Map<Id, List<SObject>>{};
			for (Contact contact : this.contacts) {
				this.addToAccount(contactsByAccountId, contact);
			}
			return contactsByAccountId;
		}

		/**
		 * @description Adds a contact to its account's contacts
		 * @param contactsByAccountId Each account's contacts so far
		 * @param contact The contact
		 */
		private void addToAccount(Map<Id, List<SObject>> contactsByAccountId, Contact contact) {
			List<SObject> siblings = contactsByAccountId?.get(contact?.AccountId) ?? new List<SObject>{};
			siblings?.add(contact);
			contactsByAccountId?.put(contact?.AccountId, siblings);
		}

		/**
		 * @description Finds the contacts on the same account as the contact at a position, itself included
		 * @param index The contact's position in the batch
		 * @return The contacts, in batch order
		 */
		private List<SObject> findSiblings(Integer index) {
			Contact contact = this.contacts?.get(index);
			return this.contactsByAccountId?.get(contact?.AccountId);
		}

		/**
		 * @description Finds the first contact on the same account as the contact at a position
		 * @param index The contact's position in the batch
		 * @return The first contact, alone in a list
		 */
		private List<SObject> findFirstSibling(Integer index) {
			List<SObject> siblings = this.findSiblings(index);
			SObject firstSibling = siblings?.get(0);
			return new List<SObject>{ firstSibling };
		}

		/**
		 * @description Finds the other contacts on the same account as the contact at a position
		 * @param index The contact's position in the batch
		 * @return The contacts, in batch order, without the contact itself
		 */
		private List<SObject> findOtherSiblings(Integer index) {
			Contact contact = this.contacts?.get(index);
			List<SObject> siblings = this.findSiblings(index)?.clone();
			Integer selfIndex = siblings?.indexOf(contact);
			siblings?.remove(selfIndex);
			return siblings;
		}
	}

	/** @description Answers every query with the same rows, recording each so tests can check how it was built */
	private class QuerySpy implements MockSoql.Simulator {
		/** @description Each query the action ran, in order */
		private List<Soql> queries;
		/** @description The rows every query returns */
		private List<SObject> rows;

		/**
		 * @description Sets the rows every query returns
		 * @param rows The rows, in the order the database would return them
		 */
		private QuerySpy(List<SObject> rows) {
			this.queries = new List<Soql>{};
			this.rows = rows;
		}

		/**
		 * @description Records the query, returning the rows
		 * @param queryToMock The query the action ran
		 * @return The rows
		 */
		public List<Object> simulateQuery(Soql queryToMock) {
			this.queries?.add(queryToMock);
			return this.rows;
		}
	}
}
