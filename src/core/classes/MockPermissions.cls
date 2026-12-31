/**
 * @description Grants and revokes custom permissions in memory, without permission sets or their assignments
 * The latest call wins: `grant`/`revoke` set one user's state, and `grantToAll`/`revokeFromAll` reset every user's
 */
@IsTest
global class MockPermissions extends Permissions {
	// **** PUBLIC **** //
	/**
	 * @description Built by DatabaseLayer; tests reach it via DatabaseLayer.Permissions after enabling mocks
	 * @param factory The DatabaseLayer factory instance
	 */
	public MockPermissions(DatabaseLayer factory) {
		super(factory);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.grant()` instead, which this calls; it will be removed in v5.0.0
	 * Grants a custom permission to the running user
	 * @param permissionName The API name of the custom permission
	 */
	global static void grant(String permissionName) {
		MockDatabase.Permissions?.grant(permissionName);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.grant()` instead, which this calls; it will be removed in v5.0.0
	 * Grants a custom permission to the specified user
	 * @param permissionName The API name of the custom permission
	 * @param user The user to grant the permission to
	 */
	global static void grant(String permissionName, User user) {
		MockDatabase.Permissions?.grant(permissionName, user);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.grant()` instead, which this calls; it will be removed in v5.0.0
	 * Grants a custom permission to the specified users
	 * @param permissionName The API name of the custom permission
	 * @param users The users to grant the permission to
	 */
	global static void grant(String permissionName, List<User> users) {
		MockDatabase.Permissions?.grant(permissionName, users);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.grantToAll()` instead, which this calls; it will be removed in v5.0.0
	 * Grants a custom permission to all users, overriding any previous user-specific grants or revokes
	 * @param permissionName The API name of the custom permission
	 */
	global static void grantToAll(String permissionName) {
		MockDatabase.Permissions?.grantToAll(permissionName);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.revoke()` instead, which this calls; it will be removed in v5.0.0
	 * Revokes a custom permission from the running user
	 * @param permissionName The API name of the custom permission
	 */
	global static void revoke(String permissionName) {
		MockDatabase.Permissions?.revoke(permissionName);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.revoke()` instead, which this calls; it will be removed in v5.0.0
	 * Revokes a custom permission from the specified user
	 * @param permissionName The API name of the custom permission
	 * @param user The user to revoke the permission from
	 */
	global static void revoke(String permissionName, User user) {
		MockDatabase.Permissions?.revoke(permissionName, user);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.revoke()` instead, which this calls; it will be removed in v5.0.0
	 * Revokes a custom permission from the specified users
	 * @param permissionName The API name of the custom permission
	 * @param users The users to revoke the permission from
	 */
	global static void revoke(String permissionName, List<User> users) {
		MockDatabase.Permissions?.revoke(permissionName, users);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Permissions.revokeFromAll()` instead, which this calls; it will be removed in v5.0.0
	 * Revokes a custom permission from all users, overriding any previous user-specific grants or revokes
	 * @param permissionName The API name of the custom permission
	 */
	global static void revokeFromAll(String permissionName) {
		MockDatabase.Permissions?.revokeFromAll(permissionName);
	}

	/**
	 * @description Checks the running user's mocked state for a custom permission, falling back to the all-users state
	 * @param permissionName The API name of the custom permission
	 * @return True if the permission was granted to the running user
	 */
	protected override Boolean checkPermission(String permissionName) {
		return MockDatabase.Permissions?.isGranted(permissionName);
	}

	// **** PRIVATE **** //
	/** @description A new User each time, since tests can switch the running user with System.runAs */
	private static User runningUser {
		get {
			return new User(Id = UserInfo.getUserId());
		}
	}

	/**
	 * @description Lowercases a permission name for use as a map key, since the platform ignores its case
	 * @param permissionName The API name of the custom permission
	 * @return The lowercased permission name
	 */
	private static String toKey(String permissionName) {
		return permissionName?.toLowerCase();
	}

	// **** INNER TYPES **** //
	/** @description The custom permission share of MockDatabase: each permission's state for all users and per user */
	global class State {
		/** @description Each permission's state for users without a user-specific state, keyed by `toKey` */
		private final Map<String, Boolean> defaultStates;
		/** @description Each permission's user-specific states, keyed by `toKey`, then by user Id */
		private final Map<String, Map<Id, Boolean>> userStates;

		/** @description Private, since callers read the current one from MockDatabase.Permissions */
		@TestVisible
		private State() {
			this.defaultStates = new Map<String, Boolean>{};
			this.userStates = new Map<String, Map<Id, Boolean>>{};
		}

		/**
		 * @description Grants a custom permission to the running user
		 * @param permissionName The API name of the custom permission
		 */
		global void grant(String permissionName) {
			this.grant(permissionName, MockPermissions.runningUser);
		}

		/**
		 * @description Grants a custom permission to the specified user
		 * @param permissionName The API name of the custom permission
		 * @param user The user to grant the permission to
		 */
		global void grant(String permissionName, User user) {
			this.grant(permissionName, new List<User>{ user });
		}

		/**
		 * @description Grants a custom permission to the specified users
		 * @param permissionName The API name of the custom permission
		 * @param users The users to grant the permission to
		 */
		global void grant(String permissionName, List<User> users) {
			this.setUserStates(permissionName, users, true);
		}

		/**
		 * @description Grants a custom permission to all users, overriding any previous user-specific grants or revokes
		 * @param permissionName The API name of the custom permission
		 */
		global void grantToAll(String permissionName) {
			this.setDefaultState(permissionName, true);
		}

		/**
		 * @description Revokes a custom permission from the running user
		 * @param permissionName The API name of the custom permission
		 */
		global void revoke(String permissionName) {
			this.revoke(permissionName, MockPermissions.runningUser);
		}

		/**
		 * @description Revokes a custom permission from the specified user
		 * @param permissionName The API name of the custom permission
		 * @param user The user to revoke the permission from
		 */
		global void revoke(String permissionName, User user) {
			this.revoke(permissionName, new List<User>{ user });
		}

		/**
		 * @description Revokes a custom permission from the specified users
		 * @param permissionName The API name of the custom permission
		 * @param users The users to revoke the permission from
		 */
		global void revoke(String permissionName, List<User> users) {
			this.setUserStates(permissionName, users, false);
		}

		/**
		 * @description Revokes a custom permission from all users, overriding any previous user-specific grants or revokes
		 * @param permissionName The API name of the custom permission
		 */
		global void revokeFromAll(String permissionName) {
			this.setDefaultState(permissionName, false);
		}

		/**
		 * @description Checks the running user's state for a custom permission, falling back to the all-users state
		 * @param permissionName The API name of the custom permission
		 * @return True if the permission was granted to the running user, or false if it was revoked or never granted
		 */
		private Boolean isGranted(String permissionName) {
			String key = MockPermissions.toKey(permissionName);
			Id userId = UserInfo.getUserId();
			return this.userStates?.get(key)?.get(userId) ?? this.defaultStates?.get(key) ?? false;
		}

		/**
		 * @description Sets a custom permission's state for all users, and clears any user-specific states
		 * @param permissionName The API name of the custom permission
		 * @param isGranted Whether the permission is granted
		 */
		private void setDefaultState(String permissionName, Boolean isGranted) {
			String key = MockPermissions.toKey(permissionName);
			this.defaultStates?.put(key, isGranted);
			this.userStates?.remove(key);
		}

		/**
		 * @description Sets a custom permission's state for the specified users
		 * @param permissionName The API name of the custom permission
		 * @param users The users whose state to set
		 * @param isGranted Whether the permission is granted
		 */
		private void setUserStates(String permissionName, List<User> users, Boolean isGranted) {
			String key = MockPermissions.toKey(permissionName);
			Map<Id, Boolean> states = this.userStates?.get(key) ?? new Map<Id, Boolean>{};
			for (User user : users) {
				states?.put(user?.Id, isGranted);
			}
			this.userStates?.put(key, states);
		}
	}
}
