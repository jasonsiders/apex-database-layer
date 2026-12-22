/**
 * @description Main entry point for the Apex Database Layer library. Provides singleton access to DML and SOQL providers with integrated mocking capabilities.
 */
@SuppressWarnings('PMD.AvoidGlobalModifier')
global class DatabaseLayer {
	/** @description The DML and SOQL plugins that DatabaseLayerParameter__mdt records register **/
	public static final DatabaseLayerPlugins PLUGINS;
	public static final DatabaseLayerUtils UTILS;
	private static final DatabaseLayer INSTANCE;

	private Cmdt currentCmdt;
	private Dml currentDml;
	private Duplicates currentDuplicates;
	private Permissions currentPermissions;
	private SoqlProvider currentSoql;

	/**
	 * @description Private constructor for DatabaseLayer singleton
	 */
	private DatabaseLayer() {
		this.currentCmdt = new Cmdt(this);
		this.currentDml = new Dml(this);
		this.currentDuplicates = new Duplicates(this);
		this.currentPermissions = new Permissions(this);
		this.currentSoql = new SoqlProvider(this);
	}

	// **** STATIC **** //
	static {
		INSTANCE = new DatabaseLayer();
		UTILS = new DatabaseLayerUtils(INSTANCE);
		PLUGINS = new DatabaseLayerPlugins();
		// Loads only once both are assigned: reading parameters goes through Utils, and its query through Plugins
		PLUGINS.init();
	}

	/**
	 * @description Primary access point for CMDT operations. Returns the currently configured CMDT provider instance.
	 * @return The current CMDT provider (real or mock based on configuration)
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	global static Cmdt Cmdt {
		get {
			return INSTANCE?.currentCmdt;
		}
	}
	/**
	 * @description Primary access point for DML operations. Returns the currently configured DML provider instance.
	 * @return Current DML provider (real or mock based on configuration)
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	global static Dml Dml {
		get {
			return INSTANCE?.currentDml;
		}
	}
	/**
	 * @description Primary access point for SOQL operations. Returns the currently configured SOQL provider instance.
	 * @return Current SOQL provider (real or mock based on configuration)
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	global static SoqlProvider Soql {
		get {
			return INSTANCE?.currentSoql;
		}
	}

	/**
	 * @description Convenience method to create a new SOQL query from a raw query string.
	 * @param queryString The raw SOQL query string to parse
	 * @return A configured SOQL builder instance
	 */
	global static Soql newSoql(String queryString) {
		return INSTANCE?.currentSoql?.newQuery(queryString);
	}

	/**
	 * @description Primary access point for Duplicates operations. Returns the currently configured Duplicates instance.
	 * @return The current Duplicates instance (real or mock based on configuration)
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	global static Duplicates Duplicates {
		get {
			return INSTANCE?.currentDuplicates;
		}
	}

	/**
	 * @description Primary access point for custom permission checks. Returns the currently configured Permissions instance.
	 * @return The current Permissions instance (real or mock based on configuration)
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	global static Permissions Permissions {
		get {
			return INSTANCE?.currentPermissions;
		}
	}

	/**
	 * @description Switches the DML, SOQL, Duplicates, and Permissions providers to use mock implementations for testing.
	 */
	@TestVisible
	private static void useMocks() {
		DatabaseLayer.useMockDml();
		DatabaseLayer.useMockSoql();
		DatabaseLayer.useMockDuplicates();
		DatabaseLayer.useMockPermissions();
	}

	/**
	 * @description Switches the DML provider to use mock implementation for testing.
	 * @return The mock DML instance that was configured
	 */
	@TestVisible
	private static MockDml useMockDml() {
		INSTANCE.currentDml = new MockDml(INSTANCE);
		return (MockDml) INSTANCE.currentDml;
	}

	/**
	 * @description Switches the SOQL provider to use mock implementation for testing.
	 * @return The SOQL provider configured for mocking
	 */
	@TestVisible
	private static SoqlProvider useMockSoql() {
		return INSTANCE.currentSoql?.useMocks(true);
	}

	/**
	 * @description Switches the Duplicates provider to use mock implementation for testing.
	 * @return The mock Duplicates instance that was configured
	 */
	@TestVisible
	private static MockDuplicates useMockDuplicates() {
		INSTANCE.currentDuplicates = new MockDuplicates(INSTANCE);
		return (MockDuplicates) INSTANCE.currentDuplicates;
	}

	/**
	 * @description Switches the Permissions provider to use mock implementation for testing.
	 * @return The mock Permissions instance that was configured
	 */
	@TestVisible
	private static MockPermissions useMockPermissions() {
		INSTANCE.currentPermissions = new MockPermissions(INSTANCE);
		return (MockPermissions) INSTANCE.currentPermissions;
	}

	/**
	 * @description Switches the DML provider back to real database operations.
	 * @return The real DML instance that was configured
	 */
	@TestVisible
	private static Dml useRealDml() {
		INSTANCE.currentDml = new Dml(INSTANCE);
		return INSTANCE.currentDml;
	}

	/**
	 * @description Switches the Duplicates provider back to real duplicate detection operations.
	 * @return The real Duplicates instance that was configured
	 */
	@TestVisible
	private static Duplicates useRealDuplicates() {
		INSTANCE.currentDuplicates = new Duplicates(INSTANCE);
		return INSTANCE.currentDuplicates;
	}

	/**
	 * @description Switches the Permissions provider back to real custom permission checks.
	 * @return The real Permissions instance that was configured
	 */
	@TestVisible
	private static Permissions useRealPermissions() {
		INSTANCE.currentPermissions = new Permissions(INSTANCE);
		return INSTANCE.currentPermissions;
	}

	/**
	 * @description Switches the SOQL provider back to real database operations.
	 * @return The SOQL provider configured for real operations
	 */
	@TestVisible
	private static SoqlProvider useRealSoql() {
		return INSTANCE.currentSoql?.useMocks(false);
	}

	/**
	 * @description Switches the DML, SOQL, Duplicates, and Permissions providers back to real operations.
	 */
	@TestVisible
	private static void useRealData() {
		DatabaseLayer.useRealDml();
		DatabaseLayer.useRealDuplicates();
		DatabaseLayer.useRealPermissions();
		DatabaseLayer.useRealSoql();
	}

	// **** INNER **** //
	/**
	 * @description Thrown before a SOQL query, DML statement, or cursor fetch would exceed a governor limit. Unlike
	 * the System.LimitException the platform would throw instead, it can be caught.
	 */
	global class LimitException extends Exception {
	}

	/**
	 * @description Factory class responsible for provisioning SOQL instances with proper configuration and plugin support.
	 */
	global virtual class SoqlProvider {
		protected Boolean useMocks { get; protected set; }

		/**
		 * @description Initializes a new SOQL provider instance with default configuration.
		 * Sets up plugins and configures for real database operations by default.
		 * @param factory The parent DatabaseLayer factory instance
		 */
		protected SoqlProvider(DatabaseLayer factory) {
			this.useMocks = false;
		}

		/**
		 * @description Creates a new SOQL query builder for the specified SObject type.
		 * @param objectType The SObject type to query
		 * @return A configured SOQL builder instance (real or mock based on current configuration)
		 */
		global Soql newQuery(SObjectType objectType) {
			Soql query = (this.useMocks == true) ? new MockSoql(INSTANCE) : new Soql(INSTANCE);
			return query?.setFrom(objectType)?.toSoql();
		}

		/**
		 * @description Creates a new SOQL query builder by parsing a raw SOQL string.
		 * @param queryString The raw SOQL query string to parse
		 * @return A configured SOQL builder instance (real or mock based on current configuration)
		 */
		global Soql newQuery(String queryString) {
			Soql query = (this.useMocks == true) ? new MockSoql(INSTANCE, queryString) : new Soql(queryString);
			return query?.toSoql();
		}

		private DatabaseLayer.SoqlProvider useMocks(Boolean value) {
			this.useMocks = value;
			return this;
		}
	}
}
