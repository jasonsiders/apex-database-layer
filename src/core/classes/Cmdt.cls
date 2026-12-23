/**
 * @description Provides access to Custom Metadata Type records with caching and namespace support
 * Supports both DeveloperName and qualified namespace__DeveloperName lookups
 */
global inherited sharing class Cmdt {
	// **** CONSTANTS **** //
	/** @description The field that holds a record's DeveloperName */
	@TestVisible
	private static final String DEVELOPER_NAME = 'DeveloperName';
	/** @description The field that holds a record's namespace, which qualifies its DeveloperName */
	private static final String NAMESPACE_PREFIX = 'NamespacePrefix';

	// **** MEMBERS **** //
	/** @description Each type's repository, by object API name, so ofType reuses it */
	@TestVisible
	private static Map<String, Cmdt.Repository> repos;
	/** @description Builds the repositories' queries; tests replace it to mock CMDT queries */
	@TestVisible
	private static DatabaseLayer.SoqlProvider soqlProvider;

	static {
		Cmdt.repos = new Map<String, Cmdt.Repository>{};
	}

	// **** PUBLIC **** //
	/**
	 * @description Queries with a real SoqlProvider, unless a test set soqlProvider first
	 * @param factory The DatabaseLayer factory to use for SOQL operations
	 */
	public Cmdt(DatabaseLayer factory) {
		Cmdt.soqlProvider = Cmdt.soqlProvider ?? new Cmdt.RealSoqlProvider(factory);
	}

	/**
	 * @description Gets or creates a Repository for the specified Custom Metadata Type
	 * @param objectType The SObjectType of the Custom Metadata Type
	 * @return A Repository instance for accessing records of the specified type
	 */
	global Cmdt.Repository ofType(SObjectType objectType) {
		String objectApiName = objectType?.toString();
		Cmdt.Repository repository = Cmdt.repos?.get(objectApiName) ?? new Cmdt.Repository(objectType);
		return repository;
	}

	/**
	 * @description Reads one Custom Metadata Type's records, by DeveloperName or namespace__DeveloperName
	 * Virtual, so tests and callers can swap in their own with withRepository
	 */
	global virtual class Repository {
		/** @description The type's records by qualified API name, or null until the first read */
		protected Map<String, SObject> records;
		/** @description The Custom Metadata Type this repository reads */
		protected transient SObjectType objectType;

		/**
		 * @description Registers itself, so later ofType calls for the type return it
		 * @param objectType The SObjectType of the Custom Metadata Type
		 */
		protected Repository(SObjectType objectType) {
			this.objectType = objectType;
			this.register();
		}

		/**
		 * @description Retrieves all Custom Metadata Type records as a map keyed by DeveloperName
		 * Queries only on the first call, and caches the records for later calls
		 * @return Map of DeveloperName to SObject record
		 */
		global virtual Map<String, SObject> getAll() {
			this.records = this.records ?? this.queryRecordsByName();
			return this.records;
		}

		/**
		 * @description Retrieves a specific Custom Metadata Type record by its DeveloperName
		 * @param qualifiedApiName The DeveloperName of the record to retrieve, including Namespace (if applicable)
		 * @return The SObject record, or null if not found
		 */
		global virtual SObject getInstance(String qualifiedApiName) {
			return this.getAll()?.get(qualifiedApiName);
		}

		/**
		 * @description Inject a custom repository object to handle CMDT retrieval instead of the current instance
		 * @param repository The repository object to use to retrieve objects of the current type going forward
		 * @return The same repository object passed as an input
		 */
		global Cmdt.Repository withRepository(Cmdt.Repository repository) {
			repository?.register();
			return repository;
		}

		/**
		 * @description Builds the base SOQL query for the Custom Metadata Type
		 * @return A Soql query builder instance
		 */
		protected virtual Soql buildQuery() {
			Soql query = Cmdt.soqlProvider
				?.newQuery(this.objectType)
				?.setAccessLevel(System.AccessLevel.SYSTEM_MODE)
				?.toSoql();
			this.selectAllFieldsExceptLongText(query);
			return query;
		}

		/**
		 * @description Map each custom metadata record by its QualifiedApiName (NamespacePrefix + DeveloperName)
		 * @param records A list of custom metadata SObject records
		 * @return A map of custom metadata SObject records by their QualifiedApiName
		 */
		protected Map<String, SObject> mapByQualifiedApiName(List<SObject> records) {
			Map<String, SObject> results = new Map<String, SObject>{};
			for (SObject record : records) {
				String key = this.getQualifiedApiName(record);
				results?.put(key, record);
			}
			return results;
		}

		/**
		 * @description Executes the query to retrieve all Custom Metadata Type records
		 * @return List of SObject records
		 */
		protected virtual List<SObject> queryAll() {
			return this.buildQuery()?.query();
		}

		/** @description Registers this repository instance for the associated SObjectType */
		protected void register() {
			String objectApiName = this.objectType?.toString();
			Cmdt.repos?.put(objectApiName, this);
		}

		/**
		 * @description Adds all fields except long text area fields to the query
		 * @param query The Soql query builder to modify
		 */
		protected void selectAllFieldsExceptLongText(Soql.Builder query) {
			List<SObjectField> allFields = this.objectType?.getDescribe()?.fields?.getMap()?.values();
			for (SObjectField field : allFields) {
				this.selectFieldUnlessLongText(query, field);
			}
		}

		/**
		 * @description Queries the type's records and maps them by qualified API name
		 * @return The records, by qualified API name
		 */
		private Map<String, SObject> queryRecordsByName() {
			List<SObject> results = this.queryAll();
			return this.mapByQualifiedApiName(results);
		}

		/**
		 * @description Joins a record's namespace, if any, and DeveloperName, the way Apex's getInstance keys them
		 * @param record A custom metadata record
		 * @return The record's qualified API name, ex: ns__Name, or Name without a namespace
		 */
		private String getQualifiedApiName(SObject record) {
			String namespace = (String) record?.get(Cmdt.NAMESPACE_PREFIX);
			String developerName = (String) record?.get(Cmdt.DEVELOPER_NAME);
			Set<String> components = new Set<String>{ namespace, developerName };
			components?.remove(null);
			return String.join(components, '__');
		}

		/**
		 * @description Selects a field whose length fits in 255 characters, which leaves out long text area fields
		 * @param query The Soql query builder to modify
		 * @param field The field to select, if it isn't long text
		 */
		private void selectFieldUnlessLongText(Soql.Builder query, SObjectField field) {
			DescribeFieldResult describe = field?.getDescribe();
			Integer length = describe?.getLength() ?? 0;
			if (length <= 255) {
				query?.addSelect(field);
			}
		}
	}

	// **** PRIVATE **** //
	/**
	 * @description A SoqlProvider that always builds real Soql queries
	 * CMDT reads stay real, even when tests mock every other query with MockSoql
	 */
	private class RealSoqlProvider extends DatabaseLayer.SoqlProvider {
		/**
		 * @description The parent constructor already turns mocks off
		 * @param factory The DatabaseLayer factory to use for SOQL operations
		 */
		private RealSoqlProvider(DatabaseLayer factory) {
			super(factory);
		}
	}
}
