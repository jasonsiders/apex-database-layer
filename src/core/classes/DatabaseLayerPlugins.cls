/**
 * @description Loads the DML and SOQL plugins that DatabaseLayerParameter__mdt records register, and holds the
 * built-in loggers that can be registered as either plugin.
 */
public class DatabaseLayerPlugins {
	// Note: These properties do not use traditional naming conventions to support a 'namespace-like' API
	/**
	 * @description The DML pre and post processor registered by the DmlPreAndPostProcessor parameter, or null
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	@TestVisible
	public Dml.PreAndPostProcessor Dml { get; private set; }
	/**
	 * @description The SOQL pre and post processor registered by the SoqlPreAndPostProcessor parameter, or null
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	@TestVisible
	public Soql.PreAndPostProcessor Soql { get; private set; }

	/**
	 * @description Initialize the Dml/Soql plugins based on current DatabaseLayerParameter__mdt values
	 */
	public void init() {
		DatabaseLayer.Utils?.resetParameters();
		Object dmlPlugin = this.initPlugin('DmlPreAndPostProcessor');
		Object soqlPlugin = this.isSharedPlugin(dmlPlugin) ? dmlPlugin : this.initPlugin('SoqlPreAndPostProcessor');
		// Skips a plugin of the wrong type, since a TypeException here would break every DatabaseLayer call
		this.Dml = (dmlPlugin instanceof Dml.PreAndPostProcessor) ? (Dml.PreAndPostProcessor) dmlPlugin : null;
		this.Soql = (soqlPlugin instanceof Soql.PreAndPostProcessor) ? (Soql.PreAndPostProcessor) soqlPlugin : null;
	}

	/**
	 * @description Initializes a plugin instance based on a named DatabaseLayerParameter__mdt record.
	 * @param parameterName The DeveloperName of the parameter containing the plugin class name
	 * @return The instantiated plugin object, or null if initialization fails
	 */
	// A plugin that fails to load is skipped with a warning, so a bad parameter can't break every operation
	@SuppressWarnings('PMD.AvoidDebugStatements')
	public Object initPlugin(String parameterName) {
		String className;
		try {
			className = DatabaseLayer.Utils?.getParameter(parameterName);
			return (className != null) ? Type.forName(className)?.newInstance() : null;
		} catch (Exception error) {
			String source = DatabaseLayerPlugins.class.getName();
			String msg = source + ': Invalid "' + parameterName + '": "' + className + '". Details: ' + error;
			System.debug(System.LoggingLevel.WARN, msg);
			return null;
		}
	}

	/**
	 * @description Checks whether the SOQL parameter names the class the DML plugin loaded from. One instance then
	 * serves both, so it loads once, and a NebulaLogger without Nebula warns once.
	 * @param dmlPlugin The loaded DML plugin, or null
	 * @return True when the DML plugin loaded and both parameters name its class
	 */
	private Boolean isSharedPlugin(Object dmlPlugin) {
		Boolean isShared = false;
		// Reads the parameters only once the DML plugin loaded: they're cached by then, so the reads can't throw
		if (dmlPlugin != null) {
			String dmlClassName = DatabaseLayer.Utils?.getParameter('DmlPreAndPostProcessor');
			String soqlClassName = DatabaseLayer.Utils?.getParameter('SoqlPreAndPostProcessor');
			isShared = dmlClassName == soqlClassName;
		}
		return isShared;
	}

	/**
	 * @description Finds Nebula's CallableLogger: managed installs use the Nebula namespace, unlocked ones none
	 * @return A new CallableLogger, or null when Nebula isn't installed
	 */
	// Static, so NebulaLogger's constructor can pass its result to this(); inner classes can't declare static methods
	private static System.Callable findNebulaLogger() {
		// An empty namespace, since the managed package's Type.forName('CallableLogger') can't see local classes
		System.Type callableType = System.Type.forName('Nebula', 'CallableLogger') ??
			System.Type.forName('', 'CallableLogger');
		Object logger = callableType?.newInstance();
		// An unrelated class named CallableLogger counts as no Nebula, instead of failing the plugin
		return (logger instanceof System.Callable) ? (System.Callable) logger : null;
	}

	// **** INNER **** //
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
				DatabaseLayerPlugins.LogEntry entry = new DatabaseLayerPlugins.LogEntry(this.preAndPostLevel, lines)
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
				DatabaseLayerPlugins.LogEntry entry = new DatabaseLayerPlugins.LogEntry(this.preAndPostLevel, lines)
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
				DatabaseLayerPlugins.LogEntry entry = new DatabaseLayerPlugins.LogEntry(this.errorLevel, lines)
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
				DatabaseLayerPlugins.LogEntry entry = new DatabaseLayerPlugins.LogEntry(this.preAndPostLevel, lines);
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
				DatabaseLayerPlugins.LogEntry entry = new DatabaseLayerPlugins.LogEntry(this.preAndPostLevel, lines)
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
				DatabaseLayerPlugins.LogEntry entry = new DatabaseLayerPlugins.LogEntry(this.errorLevel, lines)
					?.setError(error);
				this.writeEntry(entry);
			}
		}

		/**
		 * @description Writes one entry with System.debug, with any records and results in its message
		 * @param entry The entry to write
		 */
		protected virtual void writeEntry(DatabaseLayerPlugins.LogEntry entry) {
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
		private LogEntry(System.LoggingLevel level, List<String> lines) {
			this.level = level;
			this.lines = lines;
		}

		/**
		 * @description Sets the records the operation read or changed
		 * @param records The records, or null
		 * @return This entry
		 */
		private DatabaseLayerPlugins.LogEntry setRecords(List<SObject> records) {
			this.records = records;
			return this;
		}

		/**
		 * @description Sets the Database.*Results a DML operation returned
		 * @param databaseResults The results, or null
		 * @return This entry
		 */
		private DatabaseLayerPlugins.LogEntry setDatabaseResults(List<Object> databaseResults) {
			this.databaseResults = databaseResults;
			return this;
		}

		/**
		 * @description Sets the exception a failed operation threw
		 * @param error The exception, or null
		 * @return This entry
		 */
		private DatabaseLayerPlugins.LogEntry setError(Exception error) {
			this.error = error;
			return this;
		}
	}

	/**
	 * @description Logs each DML and SOQL operation to Nebula Logger through its CallableLogger class, so this
	 * package doesn't depend on Nebula. Needs Nebula v4.14.10 or later; without Nebula, it warns once and does nothing.
	 * Like the DebugLogger, it never saves the log; the caller's own Logger.saveLog call saves its entries.
	 */
	public class NebulaLogger extends DatabaseLayerPlugins.DebugLogger {
		/** @description Nebula Logger's CallableLogger, or null when Nebula isn't installed **/
		private final System.Callable nebulaCallable;
		/** @description Whether Nebula takes the databaseResultList argument, which came with the ignoreOrigin action **/
		private final Boolean canAttachDatabaseResults;

		/**
		 * @description Uses Nebula's CallableLogger, when Nebula is installed
		 */
		public NebulaLogger() {
			this(DatabaseLayerPlugins.findNebulaLogger());
		}

		/**
		 * @description Tells a CallableLogger to ignore the framework's classes in each entry's origin. Without one,
		 * warns that the logger won't log. Tests pass a fake, since CI orgs don't have Nebula installed.
		 * @param nebulaCallable Nebula's CallableLogger, or null
		 */
		@TestVisible
		private NebulaLogger(System.Callable nebulaCallable) {
			this.nebulaCallable = nebulaCallable;
			this.canAttachDatabaseResults = this.nebulaCallable != null && this.ignoreOrigins();
			this.warnAboutMissingNebula();
		}

		/**
		 * @description Adds one entry to Nebula's log, tagged apex-database-layer
		 * @param entry The entry to write
		 */
		protected override void writeEntry(DatabaseLayerPlugins.LogEntry entry) {
			Map<String, Object> arguments = this.buildArguments(entry);
			this.nebulaCallable?.call('newEntry', arguments);
		}

		/**
		 * @description Turns off every entry without Nebula, so the logger does nothing
		 * @param level The entry's level
		 * @return True when Nebula is installed and the level isn't NONE
		 */
		protected override Boolean isEnabled(System.LoggingLevel level) {
			return this.nebulaCallable != null && super.isEnabled(level);
		}

		/**
		 * @description Builds the arguments of CallableLogger's newEntry action
		 * @param entry The entry to write
		 * @return The arguments
		 */
		private Map<String, Object> buildArguments(DatabaseLayerPlugins.LogEntry entry) {
			List<Object> attachedResults = this.canAttachDatabaseResults ? entry?.databaseResults : null;
			List<Object> writtenResults = this.canAttachDatabaseResults ? null : entry?.databaseResults;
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
				DatabaseLayerPlugins.class,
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
			Object output = this.nebulaCallable?.call('ignoreOrigin', arguments);
			return ((Map<String, Object>) output)?.get('isSuccess') == true;
		}

		/**
		 * @description Warns with System.debug that Nebula isn't installed
		 */
		private void warnAboutMissingNebula() {
			if (this.nebulaCallable == null) {
				String source = DatabaseLayerPlugins.NebulaLogger.class.getName();
				String message = source + ': Nebula Logger isn\'t installed, so this plugin won\'t log anything';
				List<String> lines = new List<String>{ message };
				DatabaseLayerPlugins.LogEntry warning = new DatabaseLayerPlugins.LogEntry(
					System.LoggingLevel.WARN,
					lines
				);
				// The DebugLogger's writeEntry, since this class's override writes to Nebula
				super.writeEntry(warning);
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
}
