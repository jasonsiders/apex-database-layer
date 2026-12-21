/**
 * @description Internal utility class providing framework-specific functionality in a pseudo-namespace pattern.
 */
// Inner utilities count toward the class total; no single method scores above 3
@SuppressWarnings('PMD.CognitiveComplexity')
public without sharing class DatabaseLayerUtils {
	// Matches the SOQL date literal grammar: the fixed keywords, plus the parameterized <LITERAL>:<n> forms.
	// See https://developer.salesforce.com/docs/atlas.en-us.soql_sosl.meta/soql_sosl/sforce_api_calls_soql_select_dateformats.htm
	private static final Pattern DATE_LITERAL_PATTERN = Pattern.compile(
		'(?i)^(YESTERDAY|TODAY|TOMORROW|(LAST|THIS|NEXT)_(WEEK|MONTH|QUARTER|YEAR|FISCAL_QUARTER|FISCAL_YEAR)|' +
			'(LAST|NEXT)_90_DAYS|(LAST_N|NEXT_N)_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS):\\d+|' +
			'N_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS)_AGO:\\d+)$'
	);
	// Note: These properties do not use traditional naming conventions to support a 'namespace-like' API
	/**
	 * @description Utility for converting System.AccessLevel to and from its name.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public final DatabaseLayerUtils.AccessLevels AccessLevels { get; private set; }
	/**
	 * @description Utility for managing Schema.ChildRelationship objects.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public final DatabaseLayerUtils.ChildRelationships ChildRelationships { get; private set; }
	/**
	 * @description Checks the transaction's governor limits before an operation spends them. Tests replace it to fake
	 * a spent budget.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	@TestVisible
	public DatabaseLayerUtils.Limits Limits { get; private set; }
	/**
	 * @description Utility for managing plugin implementations.
	 * Note: Plugins are loaded dynamically based on custom metadata configuration.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public final DatabaseLayerUtils.Plugins Plugins { get; private set; }
	/**
	 * @description Utility for describing objects and fields the way SOQL reads them.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public final DatabaseLayerUtils.Schema Schema { get; private set; }

	/**
	 * @description Utility for working with SObject instances.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public DatabaseLayerUtils.SObjects SObjects { get; private set; }

	/** @description Replaces Nebula's CallableLogger in tests, since CI orgs don't have Nebula installed **/
	@TestVisible
	private static System.Callable mockNebulaLogger;
	/** @description Whether a NebulaLogger has warned that Nebula isn't installed, so each transaction warns once **/
	private static Boolean hasWarnedAboutMissingNebula = false;

	private Map<String, String> parameters {
		get {
			this.parameters = this.parameters ?? this.loadParameters();
			return this.parameters;
		}
		private set;
	}

	/**
	 * @description Constructor that initializes all utility sub-components
	 * @param factory The DatabaseLayer factory instance
	 */
	@SuppressWarnings('PMD.EmptyStatementBlock')
	public DatabaseLayerUtils(DatabaseLayer factory) {
		this.AccessLevels = new DatabaseLayerUtils.AccessLevels();
		this.ChildRelationships = new DatabaseLayerUtils.ChildRelationships();
		this.Limits = new DatabaseLayerUtils.Limits();
		this.Plugins = new DatabaseLayerUtils.Plugins();
		this.Schema = new DatabaseLayerUtils.Schema();
		this.SObjects = new DatabaseLayerUtils.SObjects();
	}

	/**
	 * @description Retrieves the value of a named DatabaseLayerParameter__mdt record.
	 * @param developerName The DeveloperName of the parameter to retrieve
	 * @return The Value__c of the matching parameter, or null if not found
	 */
	public String getParameter(String developerName) {
		return this.parameters?.get(developerName);
	}

	/**
	 * @description Date literals are rendered as-is, since SOQL can't bind them, so only SOQL's own literals pass
	 * @param value The text to check, ex: LAST_N_DAYS:7
	 * @return True when the value is a SOQL date literal
	 */
	public Boolean isDateLiteral(String value) {
		return value != null && DatabaseLayerUtils.DATE_LITERAL_PATTERN?.matcher(value)?.matches() == true;
	}

	private Map<String, String> loadParameters() {
		Map<String, String> result = new Map<String, String>();
		Map<String, SObject> allParameters = DatabaseLayer.Cmdt
			?.ofType(DatabaseLayerParameter__mdt.SObjectType)
			?.getAll();
		if (allParameters != null) {
			for (SObject record : allParameters.values()) {
				DatabaseLayerParameter__mdt param = (DatabaseLayerParameter__mdt) record;
				result.put(param.DeveloperName, param.Value__c);
			}
		}
		return result;
	}

	/**
	 * @description Finds Nebula's CallableLogger: managed installs use the Nebula namespace, unlocked ones none
	 * @return A new CallableLogger, or null when Nebula isn't installed
	 */
	private static System.Callable findNebulaLogger() {
		// An empty namespace, since the managed package's Type.forName('CallableLogger') can't see local classes
		System.Type callableType = System.Type.forName('Nebula', 'CallableLogger') ??
			System.Type.forName('', 'CallableLogger');
		Object logger = callableType?.newInstance();
		// An unrelated class named CallableLogger counts as no Nebula, instead of failing the plugin
		return (logger instanceof System.Callable) ? (System.Callable) logger : null;
	}

	@TestVisible
	private void resetParameters() {
		this.parameters = null;
	}

	// **** INNER **** //
	/**
	 * @description Utility for converting System.AccessLevel, which has no name() and doesn't serialize, to and from
	 * its name, ex: for flow inputs and JSON output
	 */
	public class AccessLevels {
		/** @description Flows pass access levels as text, so each valid value maps to its System.AccessLevel **/
		private final Map<String, System.AccessLevel> levelsByName;

		/**
		 * @description Private, so only this file constructs it
		 */
		private AccessLevels() {
			this.levelsByName = new Map<String, System.AccessLevel>{
				'SYSTEM_MODE' => System.AccessLevel.SYSTEM_MODE,
				'USER_MODE' => System.AccessLevel.USER_MODE
			};
		}

		/**
		 * @description Names an access level, the reverse of {@link parse}
		 * @param level The access level
		 * @return SYSTEM_MODE, or USER_MODE for anything else, including null
		 */
		public String getName(System.AccessLevel level) {
			return (level == System.AccessLevel.SYSTEM_MODE) ? 'SYSTEM_MODE' : 'USER_MODE';
		}

		/**
		 * @description Blank runs in the safer USER_MODE; anything else must name an access level exactly, so a typo fails
		 * instead of running in a mode the caller didn't ask for
		 * @param name The access level's name, ex: from a flow input
		 * @return The matching System.AccessLevel
		 * @throws System.IllegalArgumentException When the value isn't blank, USER_MODE, or SYSTEM_MODE
		 */
		public System.AccessLevel parse(String name) {
			String levelName = String.isBlank(name) ? 'USER_MODE' : name;
			System.AccessLevel level = this.levelsByName?.get(levelName);
			if (level == null) {
				throw new IllegalArgumentException('Invalid access level: ' + levelName);
			}
			return level;
		}
	}

	/**
	 * @description Utility for retrieving and caching Schema.ChildRelationship objects from SObjectFields.
	 * Provides efficient access to relationship metadata with built-in caching for performance.
	 */
	public class ChildRelationships {
		@TestVisible
		private Map<SObjectType, DatabaseLayerUtils.CachedDescribe> describes;

		/**
		 * @description Constructor for ChildRelationships class
		 */
		private ChildRelationships() {
			this.describes = new Map<SObjectType, DatabaseLayerUtils.CachedDescribe>();
		}

		/**
		 * @description Retrieves the child relationship for a lookup field on a specific parent object type.
		 * @param lookupField The lookup field to find the relationship for
		 * @param referenceTo The parent SObject type
		 * @return The corresponding Schema.ChildRelationship
		 */
		public Schema.ChildRelationship getChildRelationshipFrom(SObjectField lookupField, SObjectType referenceTo) {
			return this.getDescribeFromCache(referenceTo)?.get(lookupField);
		}

		/**
		 * @description Retrieves the child relationship for a non-polymorphic lookup field.
		 * @param lookupField The lookup field to find the relationship for
		 * @return The corresponding Schema.ChildRelationship
		 */
		public Schema.ChildRelationship getChildRelationshipFrom(SObjectField lookupField) {
			List<SObjectType> references = lookupField?.getDescribe()?.getReferenceTo();
			// Note: the Schema.getReferenceTo() method returns a List<SObjectType>, not a single SObjectType.
			// Typically, a field is only be related to a single SObjectType; excluding polymorphic fields (ie, Task.WhatId).
			SObjectType referenceTo = references?.isEmpty() == false ? references?.get(0) : null;
			return this.getChildRelationshipFrom(lookupField, referenceTo);
		}

		private DatabaseLayerUtils.CachedDescribe getDescribeFromCache(SObjectType objectType) {
			// Retrieves a CachedDescribe object, which represents a cached Schema.ChildRelationships for the SObjectType
			DatabaseLayerUtils.CachedDescribe describe = this.describes?.containsKey(objectType)
				? this.describes?.get(objectType)
				: new DatabaseLayerUtils.CachedDescribe(objectType);
			this.describes?.put(objectType, describe);
			return describe;
		}
	}

	/**
	 * @description Logs each DML and SOQL operation with System.debug: before and after it runs, and when it fails.
	 * Register it as the DmlPreAndPostProcessor and/or SoqlPreAndPostProcessor parameter. The LoggerPreAndPostLevel
	 * and LoggerErrorLevel parameters set its levels. Subclasses override writeEntry to log elsewhere.
	 */
	// Writing to System.debug is this class's job
	@SuppressWarnings('PMD.AvoidDebugStatements')
	public virtual class DebugLogger implements Dml.PreAndPostProcessor, Soql.PreAndPostProcessor {
		/** @description The level of entries logged before and after each operation **/
		private final System.LoggingLevel preAndPostLevel;
		/** @description The level of entries logged when an operation fails **/
		private final System.LoggingLevel errorLevel;

		/**
		 * @description Reads the log levels from the LoggerPreAndPostLevel and LoggerErrorLevel parameters
		 */
		public DebugLogger() {
			this.preAndPostLevel = this.readLevel('LoggerPreAndPostLevel', System.LoggingLevel.FINEST);
			this.errorLevel = this.readLevel('LoggerErrorLevel', System.LoggingLevel.ERROR);
		}

		/**
		 * @description Logs a DML operation before it runs
		 * @param request The DML request about to run
		 */
		public void processPreDml(Dml.Request request) {
			if (this.isEnabled(this.preAndPostLevel)) {
				List<String> lines = this.describeDml('Processing', request);
				DatabaseLayerUtils.LogEntry entry = new DatabaseLayerUtils.LogEntry(this.preAndPostLevel, lines)
					?.setRecords(request?.records);
				this.writeEntry(entry);
			}
		}

		/**
		 * @description Logs a DML operation after it runs
		 * @param request The DML request that ran
		 * @param databaseResults The Database.*Results the operation returned
		 */
		public void processPostDml(Dml.Request request, List<Object> databaseResults) {
			if (this.isEnabled(this.preAndPostLevel)) {
				List<String> lines = this.describeDml('Processed', request);
				DatabaseLayerUtils.LogEntry entry = new DatabaseLayerUtils.LogEntry(this.preAndPostLevel, lines)
					?.setRecords(request?.records)
					?.setDatabaseResults(databaseResults);
				this.writeEntry(entry);
			}
		}

		/**
		 * @description Logs a DML operation that failed
		 * @param request The DML request that failed
		 * @param error The exception the operation threw
		 */
		public void processDmlError(Dml.Request request, Exception error) {
			if (this.isEnabled(this.errorLevel)) {
				List<String> lines = this.describeDml('Error processing', request);
				lines?.add(error?.toString());
				DatabaseLayerUtils.LogEntry entry = new DatabaseLayerUtils.LogEntry(this.errorLevel, lines)
					?.setRecords(request?.records)
					?.setError(error);
				this.writeEntry(entry);
			}
		}

		/**
		 * @description Logs a SOQL operation before it runs
		 * @param request The SOQL request about to run
		 */
		public void processPreSoql(Soql.Request request) {
			if (this.isEnabled(this.preAndPostLevel)) {
				List<String> lines = this.describeSoql('Processing', request);
				DatabaseLayerUtils.LogEntry entry = new DatabaseLayerUtils.LogEntry(this.preAndPostLevel, lines);
				this.writeEntry(entry);
			}
		}

		/**
		 * @description Logs a SOQL operation after it runs. Results other than records, ex: a count, go in the message.
		 * @param request The SOQL request that ran
		 * @param results The operation's results
		 */
		public void processPostSoql(Soql.Request request, Object results) {
			if (this.isEnabled(this.preAndPostLevel)) {
				List<String> lines = this.describeSoql('Processed', request);
				List<SObject> records = (results instanceof List<SObject>) ? (List<SObject>) results : null;
				if (records == null) {
					// String.valueOf, since cursors and query locators can't be serialized
					String serializedResults = String.valueOf(results);
					lines?.add('Results:\n' + serializedResults);
				}
				DatabaseLayerUtils.LogEntry entry = new DatabaseLayerUtils.LogEntry(this.preAndPostLevel, lines)
					?.setRecords(records);
				this.writeEntry(entry);
			}
		}

		/**
		 * @description Logs a SOQL operation that failed
		 * @param request The SOQL request that failed
		 * @param error The exception the operation threw
		 */
		public void processSoqlError(Soql.Request request, Exception error) {
			if (this.isEnabled(this.errorLevel)) {
				List<String> lines = this.describeSoql('Error processing', request);
				lines?.add(error?.toString());
				DatabaseLayerUtils.LogEntry entry = new DatabaseLayerUtils.LogEntry(this.errorLevel, lines)
					?.setError(error);
				this.writeEntry(entry);
			}
		}

		/**
		 * @description Writes one entry with System.debug, with any records and results in its message
		 * @param entry The entry to write
		 */
		protected virtual void writeEntry(DatabaseLayerUtils.LogEntry entry) {
			String message = this.formatMessage(entry?.lines, entry?.records, entry?.databaseResults);
			System.debug(entry?.level, message);
		}

		/**
		 * @description Builds an entry's message, with any records and results the entry can't attach
		 * @param lines The parts of the entry's message
		 * @param records The records to write into the message, or null
		 * @param databaseResults The Database.*Results to write into the message, or null
		 * @return The message
		 */
		@TestVisible
		protected String formatMessage(List<String> lines, List<SObject> records, List<Object> databaseResults) {
			this.addSerialized(lines, 'Records', records);
			this.addSerialized(lines, 'Results', databaseResults);
			return String.join(lines, '\n---\n');
		}

		/**
		 * @description Checks whether a level writes entries. Checked before building an entry, so NONE skips
		 * serializing its request and records.
		 * @param level The level
		 * @return True unless the level is NONE
		 */
		protected virtual Boolean isEnabled(System.LoggingLevel level) {
			return level != System.LoggingLevel.NONE;
		}

		/**
		 * @description Writes a warning about the logger itself, ex: a missing dependency
		 * @param message The warning
		 */
		protected void writeWarning(String message) {
			System.debug(System.LoggingLevel.WARN, message);
		}

		/**
		 * @description Adds a serialized value to an entry's message, when there is one
		 * @param lines The parts of the entry's message
		 * @param label The value's label, ex: Results
		 * @param value The value to serialize, or null
		 */
		private void addSerialized(List<String> lines, String label, Object value) {
			if (value != null) {
				String serialized = JSON.serialize(value);
				lines?.add(label + ':\n' + serialized);
			}
		}

		/**
		 * @description Describes a DML operation, ex: "DML: Processed UPDATE", and its request
		 * @param action What is happening to the operation, ex: Processed
		 * @param request The DML request
		 * @return The parts of the entry's message
		 */
		private List<String> describeDml(String action, Dml.Request request) {
			String operationName = request?.operation?.name()?.removeStart('DO_');
			String serializedRequest = JSON.serialize(request);
			return new List<String>{ 'DML: ' + action + ' ' + operationName, 'Request:\n' + serializedRequest };
		}

		/**
		 * @description Describes a SOQL operation, ex: "SOQL: Processed QUERY", and its query
		 * @param action What is happening to the operation, ex: Processed
		 * @param request The SOQL request
		 * @return The parts of the entry's message
		 */
		private List<String> describeSoql(String action, Soql.Request request) {
			return new List<String>{ 'SOQL: ' + action + ' ' + request?.operation, request?.queryString };
		}

		/**
		 * @description Reads a log level parameter
		 * @param parameterName The parameter's DeveloperName
		 * @param defaultLevel The level to use when there's no parameter, or its value isn't a System.LoggingLevel
		 * @return The level
		 */
		private System.LoggingLevel readLevel(String parameterName, System.LoggingLevel defaultLevel) {
			String levelName = DatabaseLayer.Utils?.getParameter(parameterName);
			System.LoggingLevel result = defaultLevel;
			for (System.LoggingLevel level : System.LoggingLevel.values()) {
				// Apex compares Strings without case, so "debug" matches DEBUG
				result = (level.name() == levelName) ? level : result;
			}
			return result;
		}
	}

	/**
	 * @description Checks a governor limit before an operation spends it, and throws a catchable
	 * {@link DatabaseLayer.LimitException} where the platform would throw an uncatchable System.LimitException.
	 * Tests extend it to report a spent budget.
	 */
	public virtual class Limits {
		/**
		 * @description Checks that one more DML statement, and the given number of rows, fit the budget
		 * @param numRecords The number of rows the statement spends
		 * @throws DatabaseLayer.LimitException When the statement or its rows would exceed the limit
		 */
		public void checkDml(Integer numRecords) {
			this.checkDmlStatements();
			Integer rows = this.getDmlRows() + numRecords;
			Integer maxRows = System.Limits.getLimitDmlRows();
			this.checkLimit('DML rows', rows, maxRows);
		}

		/**
		 * @description Checks that one more DML statement fits the budget, ex: for a savepoint, which spends no rows
		 * @throws DatabaseLayer.LimitException When the statement would exceed the limit
		 */
		public void checkDmlStatements() {
			Integer statements = this.getDmlStatements() + 1;
			Integer maxStatements = System.Limits.getLimitDmlStatements();
			this.checkLimit('DML statements', statements, maxStatements);
		}

		/**
		 * @description Checks that one more cursor fetch, and the rows it fetches, fit the budget. Each fetch also spends
		 * a SOQL query.
		 * @param numRows The number of rows the fetch spends
		 * @throws DatabaseLayer.LimitException When the fetch, its query, or its rows would exceed the limit
		 */
		public void checkFetch(Integer numRows) {
			this.checkQueries(0);
			Integer fetchCalls = this.getFetchCallsOnApexCursor() + 1;
			Integer maxFetchCalls = System.Limits.getLimitFetchCallsOnApexCursor();
			this.checkLimit('fetch calls on Apex cursors', fetchCalls, maxFetchCalls);
			Integer rows = this.getQueryRows() + (numRows ?? 0);
			Integer maxRows = System.Limits.getLimitQueryRows();
			this.checkLimit('query rows', rows, maxRows);
		}

		/**
		 * @description Checks that one more SOQL query, and its relationship subqueries, fit the budget
		 * @param numSubqueries The number of relationship subqueries the query spends
		 * @throws DatabaseLayer.LimitException When the query or its subqueries would exceed the limit
		 */
		public void checkQueries(Integer numSubqueries) {
			Integer queries = this.getQueries() + 1;
			Integer maxQueries = System.Limits.getLimitQueries();
			this.checkLimit('SOQL queries', queries, maxQueries);
			Integer aggregateQueries = this.getAggregateQueries() + numSubqueries;
			Integer maxAggregateQueries = System.Limits.getLimitAggregateQueries();
			this.checkLimit('aggregate queries', aggregateQueries, maxAggregateQueries);
		}

		/**
		 * @description The relationship subqueries the transaction has spent
		 * @return System.Limits.getAggregateQueries()
		 */
		protected virtual Integer getAggregateQueries() {
			return System.Limits.getAggregateQueries();
		}

		/**
		 * @description The DML rows the transaction has spent
		 * @return System.Limits.getDmlRows()
		 */
		protected virtual Integer getDmlRows() {
			return System.Limits.getDmlRows();
		}

		/**
		 * @description The DML statements the transaction has spent
		 * @return System.Limits.getDmlStatements()
		 */
		protected virtual Integer getDmlStatements() {
			return System.Limits.getDmlStatements();
		}

		/**
		 * @description The cursor fetch calls the transaction has spent
		 * @return System.Limits.getFetchCallsOnApexCursor()
		 */
		protected virtual Integer getFetchCallsOnApexCursor() {
			return System.Limits.getFetchCallsOnApexCursor();
		}

		/**
		 * @description The SOQL queries the transaction has spent
		 * @return System.Limits.getQueries()
		 */
		protected virtual Integer getQueries() {
			return System.Limits.getQueries();
		}

		/**
		 * @description The SOQL query rows the transaction has spent
		 * @return System.Limits.getQueryRows()
		 */
		protected virtual Integer getQueryRows() {
			return System.Limits.getQueryRows();
		}

		/**
		 * @description Throws where the platform would, with its wording, ex: "Too many SOQL queries: 101"
		 * @param limitName The limit's name, ex: SOQL queries
		 * @param usage The usage the operation would reach
		 * @param maximum The limit
		 * @throws DatabaseLayer.LimitException When the usage exceeds the limit
		 */
		private void checkLimit(String limitName, Integer usage, Integer maximum) {
			if (usage > maximum) {
				String message = 'Too many ' + limitName + ': ' + usage;
				DatabaseLayer.LimitException error = new DatabaseLayer.LimitException(message);
				throw error;
			}
		}
	}

	/**
	 * @description One entry from a built-in logger: its level, the parts of its message, and what a logger may
	 * attach to it
	 */
	public class LogEntry {
		/** @description The entry's level **/
		public System.LoggingLevel level { get; private set; }
		/** @description The parts of the entry's message **/
		public List<String> lines { get; private set; }
		/** @description The records the operation read or changed, or null **/
		public List<SObject> records { get; private set; }
		/** @description The Database.*Results a DML operation returned, or null **/
		public List<Object> databaseResults { get; private set; }
		/** @description The exception a failed operation threw, or null **/
		public Exception error { get; private set; }

		/**
		 * @description Starts an entry
		 * @param level The entry's level
		 * @param lines The parts of the entry's message
		 */
		public LogEntry(System.LoggingLevel level, List<String> lines) {
			this.level = level;
			this.lines = lines;
		}

		/**
		 * @description Sets the records the operation read or changed
		 * @param records The records, or null
		 * @return This entry
		 */
		public DatabaseLayerUtils.LogEntry setRecords(List<SObject> records) {
			this.records = records;
			return this;
		}

		/**
		 * @description Sets the Database.*Results a DML operation returned
		 * @param databaseResults The results, or null
		 * @return This entry
		 */
		public DatabaseLayerUtils.LogEntry setDatabaseResults(List<Object> databaseResults) {
			this.databaseResults = databaseResults;
			return this;
		}

		/**
		 * @description Sets the exception a failed operation threw
		 * @param error The exception, or null
		 * @return This entry
		 */
		public DatabaseLayerUtils.LogEntry setError(Exception error) {
			this.error = error;
			return this;
		}
	}

	/**
	 * @description Logs each DML and SOQL operation to Nebula Logger through its CallableLogger class, so this
	 * package doesn't depend on Nebula. Needs Nebula v4.14.10 or later; without Nebula, it warns once and does nothing.
	 * Like the DebugLogger, it never saves the log; the caller's own Logger.saveLog call saves its entries.
	 */
	public class NebulaLogger extends DatabaseLayerUtils.DebugLogger {
		/** @description Nebula Logger's CallableLogger, or null when Nebula isn't installed **/
		private final System.Callable nebula;
		/** @description Whether this Nebula version has the ignoreOrigin action and databaseResultList argument **/
		private final Boolean isUpstreamReleased;

		/**
		 * @description Finds Nebula, and tells it to ignore the framework's classes in each entry's origin.
		 * Without Nebula, warns once per transaction that it won't log.
		 */
		public NebulaLogger() {
			this.nebula = DatabaseLayerUtils.mockNebulaLogger ?? DatabaseLayerUtils.findNebulaLogger();
			this.isUpstreamReleased = this.nebula != null && this.ignoreOrigins();
			this.warnAboutMissingNebula();
		}

		/**
		 * @description Adds one entry to Nebula's log, tagged apex-database-layer
		 * @param entry The entry to write
		 */
		protected override void writeEntry(DatabaseLayerUtils.LogEntry entry) {
			Map<String, Object> arguments = this.buildArguments(entry);
			this.nebula?.call('newEntry', arguments);
		}

		/**
		 * @description Turns off every entry without Nebula, so the logger does nothing
		 * @param level The entry's level
		 * @return True when Nebula is installed and the level isn't NONE
		 */
		protected override Boolean isEnabled(System.LoggingLevel level) {
			return this.nebula != null && super.isEnabled(level);
		}

		/**
		 * @description Builds the arguments of CallableLogger's newEntry action
		 * @param entry The entry to write
		 * @return The arguments
		 */
		private Map<String, Object> buildArguments(DatabaseLayerUtils.LogEntry entry) {
			List<Object> attachedResults = this.isUpstreamReleased ? entry?.databaseResults : null;
			List<Object> writtenResults = this.isUpstreamReleased ? null : entry?.databaseResults;
			String message = this.formatMessage(entry?.lines, null, writtenResults);
			// Nebula v4.14.10 through v4.15.x read tags as a List<String>
			Map<String, Object> arguments = new Map<String, Object>{
				'loggingLevel' => entry?.level?.name(),
				'message' => message,
				'tags' => new List<String>{ 'apex-database-layer' }
			};
			// Nebula throws on a null value for these arguments, so leave each out instead
			this.putIfPresent(arguments, 'recordList', entry?.records);
			this.putIfPresent(arguments, 'exception', entry?.error);
			this.putIfPresent(arguments, 'databaseResultList', attachedResults);
			return arguments;
		}

		/**
		 * @description Tells Nebula to ignore each framework class in entry origins
		 * @return Whether Nebula has the ignoreOrigin action. Older versions return isSuccess false for it, and also
		 * lack the databaseResultList argument
		 */
		private Boolean ignoreOrigins() {
			List<System.Type> origins = new List<System.Type>{
				DatabaseLayer.class,
				DatabaseLayerUtils.class,
				Dml.class,
				MockDml.class,
				MockRecord.class,
				MockSoql.class,
				Soql.class
			};
			Boolean isSupported = true;
			for (System.Type origin : origins) {
				// Stops after the first failure, since each one costs a caught exception inside Nebula
				isSupported = isSupported && this.ignoreOrigin(origin);
			}
			return isSupported;
		}

		/**
		 * @description Tells Nebula to ignore one class in entry origins
		 * @param origin The class to ignore
		 * @return Whether Nebula ignored it
		 */
		private Boolean ignoreOrigin(System.Type origin) {
			Map<String, Object> arguments = new Map<String, Object>{ 'apexType' => origin };
			Object output = this.nebula?.call('ignoreOrigin', arguments);
			return ((Map<String, Object>) output)?.get('isSuccess') == true;
		}

		/**
		 * @description Warns that Nebula isn't installed, unless another NebulaLogger already did this transaction
		 */
		private void warnAboutMissingNebula() {
			if (this.nebula == null && DatabaseLayerUtils.hasWarnedAboutMissingNebula == false) {
				String source = DatabaseLayerUtils.NebulaLogger.class.getName();
				this.writeWarning(source + ': Nebula Logger isn\'t installed, so this plugin won\'t log anything');
				DatabaseLayerUtils.hasWarnedAboutMissingNebula = true;
			}
		}

		/**
		 * @description Adds an argument when it has a value
		 * @param arguments The newEntry arguments
		 * @param key The argument's name
		 * @param value The argument's value, or null
		 */
		private void putIfPresent(Map<String, Object> arguments, String key, Object value) {
			if (value != null) {
				arguments?.put(key, value);
			}
		}
	}

	/**
	 * @description Utility for managing and initializing plugin implementations.
	 */
	@SuppressWarnings('PMD.AvoidDebugStatements')
	public class Plugins {
		/**
		 * @description The DML pre and post processor instance for this plugin configuration.
		 */
		@SuppressWarnings('PMD.PropertyNamingConventions')
		public Dml.PreAndPostProcessor Dml { get; private set; }
		/**
		 * @description The SOQL pre and post processor instance for this plugin configuration.
		 */
		@SuppressWarnings('PMD.PropertyNamingConventions')
		public Soql.PreAndPostProcessor Soql { get; private set; }

		/**
		 * @description Initializes a plugin instance based on a named DatabaseLayerParameter__mdt record.
		 * @param parameterName The DeveloperName of the parameter containing the plugin class name
		 * @return The instantiated plugin object, or null if initialization fails
		 */
		public Object initPlugin(String parameterName) {
			String className;
			try {
				className = DatabaseLayer.Utils?.getParameter(parameterName);
				return (className != null) ? Type.forName(className)?.newInstance() : null;
			} catch (Exception error) {
				String source = DatabaseLayerUtils.Plugins.class.getName();
				String msg = source + ': Invalid "' + parameterName + '": "' + className + '". Details: ' + error;
				System.debug(System.LoggingLevel.WARN, msg);
				return null;
			}
		}

		/**
		 * @description Initialize the Dml/Soql plugins based on current DatabaseLayerParameter__mdt values
		 */
		/* prettier-ignore */
		public void init() {
			DatabaseLayer.Utils?.resetParameters();
			Object dmlPlugin = this.initPlugin('DmlPreAndPostProcessor');
			Object soqlPlugin = this.initPlugin('SoqlPreAndPostProcessor');
			// Skips a plugin of the wrong type, since a TypeException here would break every DatabaseLayer call
			this.Dml = (dmlPlugin instanceof Dml.PreAndPostProcessor) ? (Dml.PreAndPostProcessor) dmlPlugin : null;
			this.Soql = (soqlPlugin instanceof Soql.PreAndPostProcessor) ? (Soql.PreAndPostProcessor) soqlPlugin : null;
		}
	}

	/**
	 * @description Utility for describing objects and fields the way SOQL reads them.
	 */
	public class Schema {
		/** @description Each object's lookups by relationship name, since indexing them describes every field **/
		private final Map<String, Map<String, SObjectField>> lookupsByObject;
		/** @description The object SOQL resolves a name-pointing lookup to, ex: Case.Owner **/
		private final String polymorphicEntity;
		/** @description Objects SOQL resolves their name-pointing lookups to, ex: ObjectPermissions.Parent **/
		private final Set<String> selfResolvingEntities;

		/**
		 * @description Private, so only this file constructs it
		 */
		private Schema() {
			this.lookupsByObject = new Map<String, Map<String, SObjectField>>{};
			this.polymorphicEntity = 'Name';
			this.selfResolvingEntities = new Set<String>{ 'LegalEntity', 'PermissionSet' };
		}

		/**
		 * @description Lightning only shows an AuraHandledException's message, so editors that call this show the reason
		 * @param objectApiName The object to describe
		 * @return The object's fields
		 * @throws System.AuraHandledException When the object doesn't exist
		 */
		public List<SObjectField> describeFields(String objectApiName) {
			try {
				DescribeSObjectResult objectDescribe = this.describeObject(objectApiName);
				return objectDescribe?.fields?.getMap()?.values();
			} catch (System.InvalidParameterValueException error) {
				String message = error?.getMessage();
				throw new System.AuraHandledException(message);
			}
		}

		/**
		 * @description Describes an object, DEFERRED so its fields are only described once read
		 * @param objectApiName The object's API name
		 * @return The object's describe
		 * @throws System.InvalidParameterValueException When the object doesn't exist
		 */
		public DescribeSObjectResult describeObject(String objectApiName) {
			List<String> objectApiNames = new List<String>{ objectApiName };
			// This class's name hides the Schema namespace's methods
			List<DescribeSObjectResult> objects = System.Schema.describeSObjects(
				objectApiNames,
				SObjectDescribeOptions.DEFERRED
			);
			return objects?.get(0);
		}

		/**
		 * @description Describes an object by its token, DEFERRED so its fields are only described once read
		 * @param objectType The object
		 * @return The object's describe, or null without an object
		 */
		public DescribeSObjectResult describeObject(SObjectType objectType) {
			return objectType?.getDescribe(SObjectDescribeOptions.DEFERRED);
		}

		/**
		 * @description Finds an object's lookup by its relationship name, ex: Contact.AccountId for "Account"
		 * @param objectDescribe The object holding the lookup
		 * @param relationshipName The relationship name, in any case
		 * @return The lookup, or null when the object has no relationship by that name
		 */
		public SObjectField findLookup(DescribeSObjectResult objectDescribe, String relationshipName) {
			Map<String, SObjectField> lookups = this.mapLookups(objectDescribe);
			String key = relationshipName?.toLowerCase();
			return lookups?.get(key);
		}

		/**
		 * @description Maps an object's lookups by relationship name, once per object per transaction
		 * @param objectDescribe The object holding the lookups
		 * @return The lookups, by lower-cased relationship name
		 */
		private Map<String, SObjectField> mapLookups(DescribeSObjectResult objectDescribe) {
			String objectName = objectDescribe?.getName();
			Map<String, SObjectField> lookups = this.lookupsByObject?.get(objectName) ??
				this.indexLookups(objectDescribe);
			this.lookupsByObject?.put(objectName, lookups);
			return lookups;
		}

		/**
		 * @description Indexes an object's lookups by relationship name, describing each of its fields
		 * @param objectDescribe The object holding the lookups
		 * @return The lookups, by lower-cased relationship name
		 */
		private Map<String, SObjectField> indexLookups(DescribeSObjectResult objectDescribe) {
			Map<String, SObjectField> lookups = new Map<String, SObjectField>{};
			List<SObjectField> fields = objectDescribe?.fields?.getMap()?.values() ?? new List<SObjectField>{};
			for (SObjectField field : fields) {
				String key = field?.getDescribe()?.getRelationshipName()?.toLowerCase();
				if (key != null) {
					lookups?.put(key, field);
				}
			}
			return lookups;
		}

		/**
		 * @description Follows relationships from an object to the lookups that reach a parent, ex: Contact.AccountId,
		 * then Account.OwnerId, for "Account.Owner" from Contact
		 * @param objectDescribe The object the path starts from
		 * @param relationshipPath Relationship names joined by dots, in any case
		 * @return The lookups, in order; empty for a blank path, the object itself
		 * @throws System.IllegalArgumentException When the path names a relationship that doesn't exist
		 */
		public List<SObjectField> findLookups(DescribeSObjectResult objectDescribe, String relationshipPath) {
			List<String> relationshipNames = String.isBlank(relationshipPath)
				? new List<String>{}
				: relationshipPath.split('\\.');
			List<SObjectField> lookups = new List<SObjectField>{};
			SObjectField lookup;
			for (String relationshipName : relationshipNames) {
				// Each step's object is the previous lookup's parent, so the path's last parent is never described
				DescribeSObjectResult child = (lookup == null) ? objectDescribe : this.describeParent(lookup);
				lookup = this.findRequiredLookup(child, relationshipName, relationshipPath);
				lookups?.add(lookup);
			}
			return lookups;
		}

		/**
		 * @description Names the object SOQL resolves a lookup's relationship to. A name-pointing lookup, ex: Case.OwnerId
		 * or AccountHistory.CreatedById, resolves to the Name object, the only one whose fields SOQL allows on it without
		 * TYPEOF, unless it points only to an object in selfResolvingEntities. Other lookups resolve to their first
		 * object, even with several, ex: Document.FolderId to Folder
		 * @param lookup The lookup's describe
		 * @return The object's name, or null for a field that isn't a lookup
		 */
		public String toEntityName(DescribeFieldResult lookup) {
			List<SObjectType> parentTypes = lookup?.getReferenceTo();
			String firstParent = parentTypes?.isEmpty() == false ? parentTypes?.get(0)?.toString() : null;
			// Apex's describe can't tell these apart; probing every target type in an org found only these
			Boolean isSelfResolving = parentTypes?.size() == 1 && this.selfResolvingEntities?.contains(firstParent);
			Boolean isPolymorphic = lookup?.isNamePointing() == true && isSelfResolving == false;
			return isPolymorphic ? this.polymorphicEntity : firstParent;
		}

		/**
		 * @description Describes the object SOQL resolves a lookup to, per {@link toEntityName}
		 * @param lookup The lookup
		 * @return The parent object's describe
		 */
		public DescribeSObjectResult describeParent(SObjectField lookup) {
			DescribeFieldResult lookupDescribe = lookup?.getDescribe();
			String parentName = this.toEntityName(lookupDescribe);
			return this.describeObject(parentName);
		}

		/**
		 * @description Finds one step of a relationship path
		 * @param child The object holding the lookup
		 * @param relationshipName The relationship name
		 * @param relationshipPath The whole path, for the error
		 * @return The lookup
		 * @throws System.IllegalArgumentException When the object has no relationship by that name
		 */
		private SObjectField findRequiredLookup(
			DescribeSObjectResult child,
			String relationshipName,
			String relationshipPath
		) {
			SObjectField lookup = this.findLookup(child, relationshipName);
			if (lookup == null) {
				String objectName = child?.getName();
				throw new IllegalArgumentException('Invalid relationship for ' + objectName + ': ' + relationshipPath);
			}
			return lookup;
		}
	}

	/**
	 * @description Utility for working with SObject instances and performing common transformations.
	 */
	public class SObjects {
		@SuppressWarnings('PMD.EmptyStatementBlock')
		private SObjects() {
			// Don't allow construction outside of this file
		}

		/**
		 * @description Converts a collection of record IDs into a list of SObject instances with those IDs.
		 * @param recordIds The collection of record IDs to convert
		 * @return List of SObject instances with the provided IDs
		 */
		public List<SObject> newSObjects(Iterable<Id> recordIds) {
			// Converts a List<Id> into a List<SObject> with those Ids:
			List<SObject> records = new List<SObject>();
			for (Id recordId : recordIds) {
				SObject record = recordId?.getSObjectType()?.newSObject(recordId);
				records?.add(record);
			}
			return records;
		}

		/**
		 * @description Converts a single record ID into an SObject instance with that ID.
		 * @param recordId The record ID to convert
		 * @return SObject instance with the provided ID
		 */
		public SObject newSObject(Id recordId) {
			return this.newSObjects(new List<Id>{ recordId })?.get(0);
		}
	}

	private class CachedDescribe {
		// Object used to map & cache Schema.ChildRelationships by their lookup field.
		// Useful since the operation to retrieve Schema.ChildRelationships from an object can be expensive,
		// and Salesforce's built in Schema caching mechanism doesn't seem to handle this.
		// Note: In the future, consider upgrading this to use actual System.Cache.
		private Map<SObjectField, Schema.ChildRelationship> relationshipMap;

		/**
		 * @description Constructor that initializes the cached relationships for the specified object type.
		 * @param objectType The SObject type to cache relationships for
		 */
		public CachedDescribe(SObjectType objectType) {
			this.mapRelationships(objectType);
		}

		/**
		 * @description Retrieves the cached child relationship for the specified field.
		 * @param field The SObjectField to get the relationship for
		 * @return The corresponding Schema.ChildRelationship or null if not found
		 */
		public Schema.ChildRelationship get(SObjectField field) {
			return this.relationshipMap?.get(field);
		}

		private List<Schema.ChildRelationship> getRelationshipList(SObjectType objectType) {
			DescribeSObjectResult objectDescribe = DatabaseLayer.Utils.Schema.describeObject(objectType);
			return objectDescribe?.getChildRelationships() ?? new List<Schema.ChildRelationship>{};
		}

		private void mapRelationships(SObjectType objectType) {
			this.relationshipMap = new Map<SObjectField, Schema.ChildRelationship>();
			for (Schema.ChildRelationship relationship : this.getRelationshipList(objectType)) {
				SObjectField field = relationship?.getField();
				this.relationshipMap?.put(field, relationship);
			}
		}
	}
}
