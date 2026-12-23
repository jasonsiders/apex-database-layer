@IsTest
private class PermissionsTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldReturnFalseForUnknownPermission() {
		Test.startTest();
		Boolean result = DatabaseLayer.Permissions?.hasPermission('Does_Not_Exist');
		Test.stopTest();

		Assert.isFalse(result, 'Running user should not have an unknown permission');
	}

	@IsTest
	private static void shouldReturnFalseForBlankPermissionName() {
		Test.startTest();
		// FeatureManagement.checkPermission throws an uncatchable exception for blank names
		Boolean result = DatabaseLayer.Permissions?.hasPermission('');
		Test.stopTest();

		Assert.isFalse(result, 'Blank permission name should return false');
	}

	@IsTest
	private static void shouldReturnFalseForNullPermissionName() {
		Test.startTest();
		Boolean result = DatabaseLayer.Permissions?.hasPermission(null);
		Test.stopTest();

		Assert.isFalse(result, 'Null permission name should return false');
	}
}
