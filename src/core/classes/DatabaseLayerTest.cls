@IsTest
private class DatabaseLayerTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldInitCmdtObject() {
		// There's only one CMDT object, and it can provision real or mock data in tests split by SObjectType
		Test.startTest();
		Cmdt result = DatabaseLayer.Cmdt;
		Test.stopTest();

		Assert.isNotNull(result, 'Did not return result');
	}

	@IsTest
	private static void shouldInitRealDmlObjectByDefault() {
		Test.startTest();
		Dml result = DatabaseLayer.Dml;
		Test.stopTest();

		Assert.isInstanceOfType(result, Dml.class, 'Should be Dml');
		Assert.isNotInstanceOfType(result, MockDml.class, 'Should not be MockDml');
	}

	@IsTest
	private static void shouldInitMockDmlObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		Dml result = DatabaseLayer.Dml;
		Test.stopTest();

		Assert.isInstanceOfType(result, Dml.class, 'Should be Dml');
		Assert.isInstanceOfType(result, MockDml.class, 'Should be MockDml');
	}

	@IsTest
	private static void shouldSwitchToRealDmlObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		DatabaseLayer.useRealData();
		Test.stopTest();

		Dml result = DatabaseLayer.Dml;
		Assert.isInstanceOfType(result, Dml.class, 'Should be Dml');
		Assert.isNotInstanceOfType(result, MockDml.class, 'Should not be MockDml');
	}

	@IsTest
	private static void shouldInitRealDuplicatesObjectByDefault() {
		Test.startTest();
		Duplicates result = DatabaseLayer.Duplicates;
		Test.stopTest();

		Assert.isInstanceOfType(result, Duplicates.class, 'Should be Duplicates');
		Assert.isNotInstanceOfType(result, MockDuplicates.class, 'Should not be MockDuplicates');
	}

	@IsTest
	private static void shouldInitMockDuplicatesObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		Duplicates result = DatabaseLayer.Duplicates;
		Test.stopTest();

		Assert.isInstanceOfType(result, Duplicates.class, 'Should be Duplicates');
		Assert.isInstanceOfType(result, MockDuplicates.class, 'Should be MockDuplicates');
	}

	@IsTest
	private static void shouldSwitchToRealDuplicatesObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		DatabaseLayer.useRealData();
		Test.stopTest();

		Duplicates result = DatabaseLayer.Duplicates;
		Assert.isInstanceOfType(result, Duplicates.class, 'Should be Duplicates');
		Assert.isNotInstanceOfType(result, MockDuplicates.class, 'Should not be MockDuplicates');
	}

	@IsTest
	private static void shouldInitRealEmailsObjectByDefault() {
		Test.startTest();
		Emails result = DatabaseLayer.Emails;
		Test.stopTest();

		Assert.isInstanceOfType(result, Emails.class, 'Should be Emails');
		Assert.isNotInstanceOfType(result, MockEmails.class, 'Should not be MockEmails');
	}

	@IsTest
	private static void shouldInitMockEmailsObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		Emails result = DatabaseLayer.Emails;
		Test.stopTest();

		Assert.isInstanceOfType(result, MockEmails.class, 'Should be MockEmails');
	}

	@IsTest
	private static void shouldSwitchToRealEmailsObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		DatabaseLayer.useRealData();
		Test.stopTest();

		Emails result = DatabaseLayer.Emails;
		Assert.isNotInstanceOfType(result, MockEmails.class, 'Should not be MockEmails');
	}

	@IsTest
	private static void shouldInitRealPermissionsObjectByDefault() {
		Test.startTest();
		Permissions result = DatabaseLayer.Permissions;
		Test.stopTest();

		Assert.isInstanceOfType(result, Permissions.class, 'Should be Permissions');
		Assert.isNotInstanceOfType(result, MockPermissions.class, 'Should not be MockPermissions');
	}

	@IsTest
	private static void shouldInitMockPermissionsObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		Permissions result = DatabaseLayer.Permissions;
		Test.stopTest();

		Assert.isInstanceOfType(result, Permissions.class, 'Should be Permissions');
		Assert.isInstanceOfType(result, MockPermissions.class, 'Should be MockPermissions');
	}

	@IsTest
	private static void shouldSwitchToRealPermissionsObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		DatabaseLayer.useRealData();
		Test.stopTest();

		Permissions result = DatabaseLayer.Permissions;
		Assert.isInstanceOfType(result, Permissions.class, 'Should be Permissions');
		Assert.isNotInstanceOfType(result, MockPermissions.class, 'Should not be MockPermissions');
	}

	@IsTest
	private static void shouldInitRealSoqlObjectByDefault() {
		Test.startTest();
		Soql result = DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		Test.stopTest();

		Assert.isInstanceOfType(result, Soql.class, 'Should be Soql');
		Assert.isNotInstanceOfType(result, MockSoql.class, 'Should not be MockSoql');
	}

	@IsTest
	private static void shouldInitMockSoqlObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		Soql result = DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		Test.stopTest();

		Assert.isInstanceOfType(result, Soql.class, 'Should be Soql');
		Assert.isInstanceOfType(result, MockSoql.class, 'Should be MockSoql: ' + result);
	}

	@IsTest
	private static void shouldSwitchToRealSoqlObject() {
		DatabaseLayer.useMocks();

		Test.startTest();
		DatabaseLayer.useRealData();
		Test.stopTest();

		Soql result = DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		Assert.isInstanceOfType(result, Soql.class, 'Should be Soql');
		Assert.isNotInstanceOfType(result, MockSoql.class, 'Should not be MockSoql');
	}
}
