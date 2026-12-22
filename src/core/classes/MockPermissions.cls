/**
 * @description Grants and revokes custom permissions in memory, without permission sets or their assignments
 * The latest call wins: `grant`/`revoke` set one user's state, and `grantToAll`/`revokeFromAll` reset every user's
 */
@SuppressWarnings('PMD.AvoidGlobalModifier')
@IsTest
global class MockPermissions extends Permissions {
	/** @description Each permission's state for users without a user-specific state, keyed by `toKey` */
	private static Map<String, Boolean> defaultStates;
	/** @description Each permission's user-specific states, keyed by `toKey`, then by user Id */
	private static Map<String, Map<Id, Boolean>> userStates;

	static {
		defaultStates = new Map<String, Boolean>{};
		userStates = new Map<String, Map<Id, Boolean>>{};
	}

	// **** PUBLIC **** //
	/**
	 * @description Grants a custom permission to the running user
	 * @param permissionName The API name of the custom permission
	 */
	global static void grant(String permissionName) {
		MockPermissions.grant(permissionName, MockPermissions.runningUser);
	}

	/**
	 * @description Grants a custom permission to the specified user
	 * @param permissionName The API name of the custom permission
	 * @param user The user to grant the permission to
	 */
	global static void grant(String permissionName, User user) {
		MockPermissions.grant(permissionName, new List<User>{ user });
	}

	/**
	 * @description Grants a custom permission to the specified users
	 * @param permissionName The API name of the custom permission
	 * @param users The users to grant the permission to
	 */
	global static void grant(String permissionName, List<User> users) {
		MockPermissions.setUserStates(permissionName, users, true);
	}

	/**
	 * @description Grants a custom permission to all users, overriding any previous user-specific grants or revokes
	 * @param permissionName The API name of the custom permission
	 */
	global static void grantToAll(String permissionName) {
		MockPermissions.setDefaultState(permissionName, true);
	}

	/**
	 * @description Revokes a custom permission from the running user
	 * @param permissionName The API name of the custom permission
	 */
	global static void revoke(String permissionName) {
		MockPermissions.revoke(permissionName, MockPermissions.runningUser);
	}

	/**
	 * @description Revokes a custom permission from the specified user
	 * @param permissionName The API name of the custom permission
	 * @param user The user to revoke the permission from
	 */
	global static void revoke(String permissionName, User user) {
		MockPermissions.revoke(permissionName, new List<User>{ user });
	}

	/**
	 * @description Revokes a custom permission from the specified users
	 * @param permissionName The API name of the custom permission
	 * @param users The users to revoke the permission from
	 */
	global static void revoke(String permissionName, List<User> users) {
		MockPermissions.setUserStates(permissionName, users, false);
	}

	/**
	 * @description Revokes a custom permission from all users, overriding any previous user-specific grants or revokes
	 * @param permissionName The API name of the custom permission
	 */
	global static void revokeFromAll(String permissionName) {
		MockPermissions.setDefaultState(permissionName, false);
	}

	/**
	 * @description Built by DatabaseLayer; tests reach it via DatabaseLayer.Permissions after enabling mocks
	 * @param factory The DatabaseLayer factory instance
	 */
	public MockPermissions(DatabaseLayer factory) {
		super(factory);
	}

	/**
	 * @description Checks the running user's mocked state for a custom permission, falling back to the all-users state.
	 * @param permissionName The API name of the custom permission
	 * @return True if the permission was granted to the running user
	 */
	protected override Boolean checkPermission(String permissionName) {
		String key = MockPermissions.toKey(permissionName);
		Id userId = UserInfo.getUserId();
		return MockPermissions.userStates?.get(key)?.get(userId) ?? MockPermissions.defaultStates?.get(key) ?? false;
	}

	// **** PRIVATE **** //
	/** @description A new User each time, since tests can switch the running user with System.runAs */
	private static User runningUser {
		get {
			return new User(Id = UserInfo.getUserId());
		}
	}

	/**
	 * @description Sets a custom permission's state for all users, and clears any user-specific states
	 * @param permissionName The API name of the custom permission
	 * @param isGranted Whether the permission is granted
	 */
	private static void setDefaultState(String permissionName, Boolean isGranted) {
		String key = MockPermissions.toKey(permissionName);
		MockPermissions.defaultStates?.put(key, isGranted);
		MockPermissions.userStates?.remove(key);
	}

	/**
	 * @description Sets a custom permission's state for the specified users
	 * @param permissionName The API name of the custom permission
	 * @param users The users whose state to set
	 * @param isGranted Whether the permission is granted
	 */
	private static void setUserStates(String permissionName, List<User> users, Boolean isGranted) {
		String key = MockPermissions.toKey(permissionName);
		Map<Id, Boolean> states = MockPermissions.userStates?.get(key) ?? new Map<Id, Boolean>{};
		for (User user : users) {
			states?.put(user?.Id, isGranted);
		}
		MockPermissions.userStates?.put(key, states);
	}

	/**
	 * @description Lowercases a permission name for use as a map key, since the platform ignores its case
	 * @param permissionName The API name of the custom permission
	 * @return The lowercased permission name
	 */
	private static String toKey(String permissionName) {
		return permissionName?.toLowerCase();
	}
}
