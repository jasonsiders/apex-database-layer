/** @description Replaces a Custom Metadata Type's records with in-memory ones, so tests don't depend on the org's */
@IsTest
global class MockCmdt {
	// **** PUBLIC **** //
	/**
	 * @description Deprecated: use `MockDatabase.Cmdt.mock()` instead, which this calls; it will be removed in v5.0.0
	 * Reuses the type's mock repository if it already has one, so records added earlier are kept
	 * @param objectType The SObjectType of the Custom Metadata Type to mock
	 * @return A MockCmdt.Repository instance that can be configured with test data
	 */
	global static MockCmdt.Repository mock(SObjectType objectType) {
		return MockDatabase.Cmdt?.mock(objectType);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Cmdt.reset()` instead, which this calls; it will be removed in v5.0.0
	 * Removes the type's repository, so the next `Cmdt.ofType` call retrieves its records again
	 * @param objectType The SObjectType to reset
	 */
	global static void reset(SObjectType objectType) {
		MockDatabase.Cmdt?.reset(objectType);
	}

	/** @description Holds Custom Metadata Type records in memory, so tests control what Cmdt returns */
	global virtual class Repository extends Cmdt.Repository {
		/**
		 * @description Protected, since tests get a repository through MockCmdt.mock
		 * @param objectType The SObjectType of the Custom Metadata Type to mock
		 */
		protected Repository(SObjectType objectType) {
			super(objectType);
			// The parent class only queries while its records are null
			this.records = new Map<String, SObject>{};
		}

		/**
		 * @description Adds multiple records from a list to the mock repository
		 * @param records List of SObject records to add
		 * @return This repository instance for method chaining
		 */
		global MockCmdt.Repository add(List<SObject> records) {
			Map<String, SObject> recordsByName = this.mapByQualifiedApiName(records);
			this.records?.putAll(recordsByName);
			return this;
		}

		/**
		 * @description Adds a single record to the mock repository
		 * @param record The SObject record to add
		 * @return This repository instance for method chaining
		 */
		global MockCmdt.Repository add(SObject record) {
			return this.add(new List<SObject>{ record });
		}

		/**
		 * @description Removes all records from the mock repository
		 * @return This repository instance for method chaining
		 */
		global MockCmdt.Repository clear() {
			this.records?.clear();
			return this;
		}

		/**
		 * @description Removes records with the specified keys from the mock repository
		 * @param keys Set of record keys to remove
		 * @return This repository instance for method chaining
		 */
		global MockCmdt.Repository remove(Set<String> keys) {
			this.records?.keySet()?.removeAll(keys);
			return this;
		}

		/**
		 * @description Removes records specified in the list from the mock repository
		 * @param records List of records to remove
		 * @return This repository instance for method chaining
		 */
		global MockCmdt.Repository remove(List<SObject> records) {
			Set<String> keys = this.mapByQualifiedApiName(records)?.keySet();
			return this.remove(keys);
		}

		/**
		 * @description Removes a single record from the mock repository
		 * @param record The SObject record to remove
		 * @return This repository instance for method chaining
		 */
		global MockCmdt.Repository remove(SObject record) {
			return this.remove(new List<SObject>{ record });
		}

		/**
		 * @description Removes a record with the specified key from the mock repository
		 * @param key The record key to remove
		 * @return This repository instance for method chaining
		 */
		global MockCmdt.Repository remove(String key) {
			return this.remove(new Set<String>{ key });
		}
	}

	/**
	 * @description The Custom Metadata Type share of MockDatabase
	 * The mock repositories stay in Cmdt's own cache, since Cmdt reads them there and can't reference test classes
	 */
	global class State {
		/** @description Private, since callers read the current one from MockDatabase.Cmdt */
		@TestVisible
		private State() {
		}

		/**
		 * @description Reuses the type's mock repository if it already has one, so records added earlier are kept
		 * @param objectType The SObjectType of the Custom Metadata Type to mock
		 * @return A MockCmdt.Repository instance that can be configured with test data
		 */
		global MockCmdt.Repository mock(SObjectType objectType) {
			String objectApiName = objectType?.toString();
			Cmdt.Repository existingRepository = Cmdt.repos?.get(objectApiName);
			MockCmdt.Repository repository = (existingRepository instanceof MockCmdt.Repository)
				? (MockCmdt.Repository) existingRepository
				: new MockCmdt.Repository(objectType);
			Cmdt.repos?.put(objectApiName, repository);
			return repository;
		}

		/**
		 * @description Removes the type's repository, so the next `Cmdt.ofType` call retrieves its records again
		 * @param objectType The SObjectType to reset
		 */
		global void reset(SObjectType objectType) {
			String objectApiName = objectType?.toString();
			Cmdt.repos?.remove(objectApiName);
		}

		/** @description Removes every mock repository, so each type's next `Cmdt.ofType` call retrieves its records */
		@TestVisible
		private void resetAll() {
			Set<String> objectApiNames = Cmdt.repos?.keySet()?.clone();
			for (String objectApiName : objectApiNames) {
				this.resetIfMocked(objectApiName);
			}
		}

		/**
		 * @description Removes a type's repository if it's a mock one, keeping the cache of real records
		 * @param objectApiName The type's API name
		 */
		private void resetIfMocked(String objectApiName) {
			if (Cmdt.repos?.get(objectApiName) instanceof MockCmdt.Repository) {
				Cmdt.repos?.remove(objectApiName);
			}
		}
	}
}
