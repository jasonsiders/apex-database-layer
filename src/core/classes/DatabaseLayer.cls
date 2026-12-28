/**
 * @description Main entry point for the Apex Database Layer library
 * Holds one provider per operation type, so tests can swap in mocks with useMocks()
 */
global class DatabaseLayer {
	// **** CONSTANTS **** //
	/** @description The DML and SOQL plugins that DatabaseLayerParameter__mdt records register */
	public static final DatabaseLayerPlugins PLUGINS;
	/** @description Framework utilities, grouped by property to read like a namespace */
	public static final DatabaseLayerUtils UTILS;
	/** @description The only instance, which holds the current providers */
	private static final DatabaseLayer INSTANCE;

	// **** MEMBERS **** //
	/** @description The provider DatabaseLayer.Cmdt returns */
	private Cmdt currentCmdt;
	/** @description The provider DatabaseLayer.Dml returns */
	private Dml currentDml;
	/** @description The provider DatabaseLayer.Duplicates returns */
	private Duplicates currentDuplicates;
	/** @description The provider DatabaseLayer.Emails returns */
	private Emails currentEmails;
	/** @description The provider DatabaseLayer.Permissions returns */
	private Permissions currentPermissions;
	/** @description The provider DatabaseLayer.Soql returns */
	private SoqlProvider currentSoql;

	static {
		INSTANCE = new DatabaseLayer();
		UTILS = new DatabaseLayerUtils(INSTANCE);
		PLUGINS = new DatabaseLayerPlugins();
		// Loads only once both are assigned: reading parameters goes through Utils, and its query through Plugins
		PLUGINS.init();
	}

	// **** PUBLIC **** //
	/** @description The CMDT provider, which reads real records unless a test mocks them with MockCmdt */
	global static Cmdt Cmdt {
		get {
			return INSTANCE?.currentCmdt;
		}
	}
	/** @description The DML provider: real, or MockDml after useMocks() */
	global static Dml Dml {
		get {
			return INSTANCE?.currentDml;
		}
	}
	/** @description The SOQL provider, which builds MockSoql queries after useMocks() */
	global static SoqlProvider Soql {
		get {
			return INSTANCE?.currentSoql;
		}
	}
	/** @description The duplicate detection provider: real, or MockDuplicates after useMocks() */
	global static Duplicates Duplicates {
		get {
			return INSTANCE?.currentDuplicates;
		}
	}
	/** @description The email provider: real, or MockEmails after useMocks() */
	global static Emails Emails {
		get {
			return INSTANCE?.currentEmails;
		}
	}
	/** @description The custom permission provider: real, or MockPermissions after useMocks() */
	global static Permissions Permissions {
		get {
			return INSTANCE?.currentPermissions;
		}
	}

	/**
	 * @description Shorthand for DatabaseLayer.Soql.newQuery(queryString)
	 * @param queryString The raw SOQL query string to parse
	 * @return A configured SOQL builder instance
	 */
	global static Soql newSoql(String queryString) {
		return INSTANCE?.currentSoql?.newQuery(queryString);
	}

	// **** PRIVATE **** //
	/** @description Private, so INSTANCE is the only instance */
	private DatabaseLayer() {
		this.currentCmdt = new Cmdt(this);
		this.currentDml = new Dml(this);
		this.currentDuplicates = new Duplicates(this);
		this.currentEmails = new Emails(this);
		this.currentPermissions = new Permissions(this);
		this.currentSoql = new SoqlProvider(this);
	}

	/** @description Switches the DML, SOQL, Duplicates, Emails, and Permissions providers to their mocks */
	@TestVisible
	private static void useMocks() {
		DatabaseLayer.useMockDml();
		DatabaseLayer.useMockSoql();
		DatabaseLayer.useMockDuplicates();
		DatabaseLayer.useMockEmails();
		DatabaseLayer.useMockPermissions();
	}

	/**
	 * @description Switches the DML provider to MockDml
	 * @return The mock DML instance that was configured
	 */
	@TestVisible
	private static MockDml useMockDml() {
		INSTANCE.currentDml = new MockDml(INSTANCE);
		return (MockDml) INSTANCE.currentDml;
	}

	/**
	 * @description Switches the SOQL provider to MockSoql queries
	 * @return The SOQL provider configured for mocking
	 */
	@TestVisible
	private static SoqlProvider useMockSoql() {
		return INSTANCE.currentSoql?.useMocks(true);
	}

	/**
	 * @description Switches the Duplicates provider to MockDuplicates
	 * @return The mock Duplicates instance that was configured
	 */
	@TestVisible
	private static MockDuplicates useMockDuplicates() {
		INSTANCE.currentDuplicates = new MockDuplicates(INSTANCE);
		return (MockDuplicates) INSTANCE.currentDuplicates;
	}

	/**
	 * @description Switches the Emails provider to MockEmails
	 * @return The mock Emails instance that was configured
	 */
	@TestVisible
	private static MockEmails useMockEmails() {
		INSTANCE.currentEmails = new MockEmails(INSTANCE);
		return (MockEmails) INSTANCE.currentEmails;
	}

	/**
	 * @description Switches the Permissions provider to MockPermissions
	 * @return The mock Permissions instance that was configured
	 */
	@TestVisible
	private static MockPermissions useMockPermissions() {
		INSTANCE.currentPermissions = new MockPermissions(INSTANCE);
		return (MockPermissions) INSTANCE.currentPermissions;
	}

	/**
	 * @description Switches the DML provider back to real database operations
	 * @return The real DML instance that was configured
	 */
	@TestVisible
	private static Dml useRealDml() {
		INSTANCE.currentDml = new Dml(INSTANCE);
		return INSTANCE.currentDml;
	}

	/**
	 * @description Switches the Duplicates provider back to real duplicate detection operations
	 * @return The real Duplicates instance that was configured
	 */
	@TestVisible
	private static Duplicates useRealDuplicates() {
		INSTANCE.currentDuplicates = new Duplicates(INSTANCE);
		return INSTANCE.currentDuplicates;
	}

	/**
	 * @description Switches the Emails provider back to real Messaging operations
	 * @return The real Emails instance that was configured
	 */
	@TestVisible
	private static Emails useRealEmails() {
		INSTANCE.currentEmails = new Emails(INSTANCE);
		return INSTANCE.currentEmails;
	}

	/**
	 * @description Switches the Permissions provider back to real custom permission checks
	 * @return The real Permissions instance that was configured
	 */
	@TestVisible
	private static Permissions useRealPermissions() {
		INSTANCE.currentPermissions = new Permissions(INSTANCE);
		return INSTANCE.currentPermissions;
	}

	/**
	 * @description Switches the SOQL provider back to real database operations
	 * @return The SOQL provider configured for real operations
	 */
	@TestVisible
	private static SoqlProvider useRealSoql() {
		return INSTANCE.currentSoql?.useMocks(false);
	}

	/** @description Switches the DML, SOQL, Duplicates, Emails, and Permissions providers back to real operations */
	@TestVisible
	private static void useRealData() {
		DatabaseLayer.useRealDml();
		DatabaseLayer.useRealDuplicates();
		DatabaseLayer.useRealEmails();
		DatabaseLayer.useRealPermissions();
		DatabaseLayer.useRealSoql();
	}

	// **** INNER TYPES **** //
	/** @description The governor limits that DatabaseLayer checks before an operation spends them */
	global enum GovernorLimit {
		AGGREGATE_QUERIES,
		DML_ROWS,
		DML_STATEMENTS,
		EMAIL_INVOCATIONS,
		FETCH_CALLS_ON_APEX_CURSOR,
		QUERIES,
		QUERY_ROWS
	}

	/**
	 * @description Thrown before a SOQL query, DML statement, or cursor fetch would exceed a governor limit
	 * Unlike the System.LimitException the platform would throw instead, it can be caught
	 */
	global class LimitException extends Exception {
	}

	/** @description Builds Soql queries, or MockSoql queries after DatabaseLayer.useMocks() */
	global virtual class SoqlProvider {
		/** @description Whether newQuery builds MockSoql queries */
		protected Boolean useMocks { get; protected set; }

		/**
		 * @description Starts with real queries
		 * @param factory The parent DatabaseLayer factory instance
		 */
		protected SoqlProvider(DatabaseLayer factory) {
			this.useMocks = false;
		}

		/**
		 * @description Creates a new SOQL query builder for the specified SObject type
		 * @param objectType The SObject type to query
		 * @return A configured SOQL builder instance (real or mock based on current configuration)
		 */
		global Soql newQuery(SObjectType objectType) {
			Soql query = (this.useMocks == true) ? new MockSoql(INSTANCE) : new Soql(INSTANCE);
			return query?.setFrom(objectType)?.toSoql();
		}

		/**
		 * @description Creates a new SOQL query builder by parsing a raw SOQL string
		 * @param queryString The raw SOQL query string to parse
		 * @return A configured SOQL builder instance (real or mock based on current configuration)
		 */
		global Soql newQuery(String queryString) {
			Soql query = (this.useMocks == true) ? new MockSoql(INSTANCE, queryString) : new Soql(queryString);
			return query?.toSoql();
		}

		/**
		 * @description Switches between real and mock queries
		 * @param value True for MockSoql queries
		 * @return This provider
		 */
		private DatabaseLayer.SoqlProvider useMocks(Boolean value) {
			this.useMocks = value;
			return this;
		}
	}
}
