/**
 * @description Shared logic of the built-in loggers, which log each DML, email, and SOQL operation before, after, and on error
 * Register DebugOnly or Nebula as a *PreAndPostProcessor parameter; the Logger*Level parameters set the levels
 */
public abstract class DatabaseLayerLogger implements Dml.PreAndPostProcessor, Emails.PreAndPostProcessor, Soql.PreAndPostProcessor {
	// **** MEMBERS **** //
	/** @description The level of entries logged before and after each operation */
	private final System.LoggingLevel preAndPostLevel;
	/** @description The level of entries logged when an operation fails */
	private final System.LoggingLevel errorLevel;

	// **** PUBLIC **** //
	/**
	 * @description Logs a DML operation before it runs
	 * @param request The DML request about to run
	 */
	public void processPreDml(Dml.Request request) {
		Boolean isPreAndPostLevelEnabled = this.isEnabled(this.preAndPostLevel);
		if (isPreAndPostLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildDmlEntry(this.preAndPostLevel, 'Processing', request);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs a DML operation after it runs
	 * @param request The DML request that ran
	 * @param databaseResults The Database.*Results the operation returned
	 */
	public void processPostDml(Dml.Request request, List<Object> databaseResults) {
		Boolean isPreAndPostLevelEnabled = this.isEnabled(this.preAndPostLevel);
		if (isPreAndPostLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildDmlEntry(this.preAndPostLevel, 'Processed', request);
			entry.databaseResults = databaseResults;
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs a DML operation that failed
	 * @param request The DML request that failed
	 * @param error The exception the operation threw
	 */
	public void processDmlError(Dml.Request request, Exception error) {
		Boolean isErrorLevelEnabled = this.isEnabled(this.errorLevel);
		if (isErrorLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildDmlEntry(this.errorLevel, 'Error processing', request);
			entry.addError(error);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs an email operation before it runs
	 * @param request The email request about to run
	 */
	public void processPreEmail(Emails.Request request) {
		Boolean isPreAndPostLevelEnabled = this.isEnabled(this.preAndPostLevel);
		if (isPreAndPostLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildEmailEntry(this.preAndPostLevel, 'Processing', request);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs an email operation after it runs, with its results in the message
	 * @param request The email request that ran
	 * @param results The operation's results, or null for a reserve
	 */
	public void processPostEmail(Emails.Request request, Object results) {
		Boolean isPreAndPostLevelEnabled = this.isEnabled(this.preAndPostLevel);
		if (isPreAndPostLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildEmailEntry(this.preAndPostLevel, 'Processed', request);
			Object loggableResults = this.summarizeEmail(results);
			// Written into the message, since Nebula's databaseResultList only takes Database results
			entry.addSerialized('Results', loggableResults);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs an email operation that failed
	 * @param request The email request that failed
	 * @param error The exception the operation threw
	 */
	public void processEmailError(Emails.Request request, Exception error) {
		Boolean isErrorLevelEnabled = this.isEnabled(this.errorLevel);
		if (isErrorLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildEmailEntry(this.errorLevel, 'Error processing', request);
			entry.addError(error);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs a SOQL operation before it runs
	 * @param request The SOQL request about to run
	 */
	public void processPreSoql(Soql.Request request) {
		Boolean isPreAndPostLevelEnabled = this.isEnabled(this.preAndPostLevel);
		if (isPreAndPostLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildSoqlEntry(this.preAndPostLevel, 'Processing', request);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs a SOQL operation after it runs
	 * Results other than records, ex: a count, go in the message
	 * @param request The SOQL request that ran
	 * @param results The operation's results
	 */
	public void processPostSoql(Soql.Request request, Object results) {
		Boolean isPreAndPostLevelEnabled = this.isEnabled(this.preAndPostLevel);
		if (isPreAndPostLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildSoqlEntry(this.preAndPostLevel, 'Processed', request);
			entry.addQueryResults(results);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Logs a SOQL operation that failed
	 * @param request The SOQL request that failed
	 * @param error The exception the operation threw
	 */
	public void processSoqlError(Soql.Request request, Exception error) {
		Boolean isErrorLevelEnabled = this.isEnabled(this.errorLevel);
		if (isErrorLevelEnabled) {
			DatabaseLayerLogger.LogEntry entry = this.buildSoqlEntry(this.errorLevel, 'Error processing', request);
			entry.addError(error);
			this.writeEntry(entry);
		}
	}

	/**
	 * @description Writes one entry wherever the logger logs
	 * @param entry The entry to write
	 */
	protected abstract void writeEntry(DatabaseLayerLogger.LogEntry entry);

	/**
	 * @description Checked before building an entry, so NONE skips serializing its request and records
	 * @param level The level
	 * @return True unless the level is NONE
	 */
	protected virtual Boolean isEnabled(System.LoggingLevel level) {
		return level != System.LoggingLevel.NONE;
	}

	// **** PRIVATE **** //
	/**
	 * @description Reads the log levels from the LoggerPreAndPostLevel and LoggerErrorLevel parameters
	 * Private, so only the inner loggers can extend this class
	 */
	private DatabaseLayerLogger() {
		this.preAndPostLevel = this.readLevel('LoggerPreAndPostLevel', System.LoggingLevel.FINEST);
		this.errorLevel = this.readLevel('LoggerErrorLevel', System.LoggingLevel.ERROR);
	}

	/**
	 * @description Starts an entry for a DML operation, ex: "DML: Processed UPDATE", with its request and records
	 * @param level The entry's level
	 * @param action What is happening to the operation, ex: Processed
	 * @param request The DML request
	 * @return The entry
	 */
	private DatabaseLayerLogger.LogEntry buildDmlEntry(System.LoggingLevel level, String action, Dml.Request request) {
		String operationName = request?.operation?.name()?.removeStart('DO_');
		String serializedRequest = JSON.serialize(request);
		String header = 'DML: ' + action + ' ' + operationName;
		List<String> lines = new List<String>{ header, 'Request:\n' + serializedRequest };
		DatabaseLayerLogger.LogEntry entry = new DatabaseLayerLogger.LogEntry(level, lines);
		entry.records = request?.records;
		return entry;
	}

	/**
	 * @description Starts an entry for an email operation, ex: "Emails: Processed SEND_EMAIL", with its request
	 * @param level The entry's level
	 * @param action What is happening to the operation, ex: Processed
	 * @param request The email request
	 * @return The entry
	 */
	private DatabaseLayerLogger.LogEntry buildEmailEntry(
		System.LoggingLevel level,
		String action,
		Emails.Request request
	) {
		String serializedRequest = JSON.serialize(request);
		String header = 'Emails: ' + action + ' ' + request?.operation;
		List<String> lines = new List<String>{ header, 'Request:\n' + serializedRequest };
		return new DatabaseLayerLogger.LogEntry(level, lines);
	}

	/**
	 * @description Swaps a rendered email for its summary, so the log leaves out its bodies and attachments
	 * @param results The operation's results
	 * @return The summary, if the results are an email; otherwise the results
	 */
	private Object summarizeEmail(Object results) {
		return (results instanceof Messaging.Email) ? new Emails.Message((Messaging.Email) results) : results;
	}

	/**
	 * @description Starts an entry for a SOQL operation, ex: "SOQL: Processed QUERY", with its query
	 * @param level The entry's level
	 * @param action What is happening to the operation, ex: Processed
	 * @param request The SOQL request
	 * @return The entry
	 */
	private DatabaseLayerLogger.LogEntry buildSoqlEntry(
		System.LoggingLevel level,
		String action,
		Soql.Request request
	) {
		String header = 'SOQL: ' + action + ' ' + request?.operation;
		List<String> lines = new List<String>{ header, request?.queryString };
		return new DatabaseLayerLogger.LogEntry(level, lines);
	}

	/**
	 * @description Reads a log level parameter
	 * @param parameterName The parameter's DeveloperName
	 * @param defaultLevel The level to use when there's no parameter, or its value isn't a System.LoggingLevel
	 * @return The level
	 */
	private System.LoggingLevel readLevel(String parameterName, System.LoggingLevel defaultLevel) {
		String levelName = DatabaseLayer.Utils?.getParameter(parameterName);
		System.LoggingLevel configuredLevel = defaultLevel;
		for (System.LoggingLevel level : System.LoggingLevel.values()) {
			// Apex compares Strings without case, so "debug" matches DEBUG
			configuredLevel = (level.name() == levelName) ? level : configuredLevel;
		}
		return configuredLevel;
	}

	// **** INNER TYPES **** //
	/** @description Logs each DML, email, and SOQL operation with System.debug */
	public class DebugOnly extends DatabaseLayerLogger {
		/**
		 * @description Writes one entry with System.debug, with any records and results in its message
		 * @param entry The entry to write
		 */
		protected override void writeEntry(DatabaseLayerLogger.LogEntry entry) {
			// Written into the message, since System.debug can't attach them
			entry?.addSerialized('Records', entry?.records);
			entry?.addSerialized('Results', entry?.databaseResults);
			String message = entry?.toMessage();
			System.debug(entry?.level, message);
		}
	}

	/**
	 * @description Logs to Nebula Logger v4.14.10+ through its CallableLogger, so this package doesn't depend on Nebula
	 * Without Nebula, it warns once and does nothing; it never saves the log, which the caller's Logger.saveLog does
	 */
	public class Nebula extends DatabaseLayerLogger {
		/** @description Nebula Logger's CallableLogger, or null when Nebula isn't installed */
		private System.Callable nebulaCallable;
		/** @description Whether Nebula takes databaseResultList, which came with the ignoreOrigin action */
		private Boolean canAttachDatabaseResults;

		/**
		 * @description Uses Nebula's CallableLogger, when Nebula is installed
		 * Public, since Type.newInstance can't call a protected or private constructor
		 */
		public Nebula() {
			System.Callable nebulaCallable = this.findNebulaLogger();
			this.connect(nebulaCallable);
		}

		/**
		 * @description Uses the given CallableLogger
		 * Tests pass a fake, since CI orgs don't have Nebula installed
		 * @param nebulaCallable Nebula's CallableLogger, or null
		 */
		@TestVisible
		private Nebula(System.Callable nebulaCallable) {
			this.connect(nebulaCallable);
		}

		/**
		 * @description Adds one entry to Nebula's log, tagged apex-database-layer
		 * @param entry The entry to write
		 */
		protected override void writeEntry(DatabaseLayerLogger.LogEntry entry) {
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
		private Map<String, Object> buildArguments(DatabaseLayerLogger.LogEntry entry) {
			List<Object> attachedResults = this.canAttachDatabaseResults ? entry?.databaseResults : null;
			List<Object> writtenResults = this.canAttachDatabaseResults ? null : entry?.databaseResults;
			entry?.addSerialized('Results', writtenResults);
			Map<String, Object> arguments = this.buildRequiredArguments(entry);
			// Nebula throws on a null value for these arguments, so leave each out instead
			this.putIfPresent(arguments, 'recordList', entry?.records);
			this.putIfPresent(arguments, 'exception', entry?.error);
			this.putIfPresent(arguments, 'databaseResultList', attachedResults);
			return arguments;
		}

		/**
		 * @description Builds the newEntry arguments every entry has: its level, message, and tags
		 * @param entry The entry to write, with everything its message needs already added
		 * @return The arguments
		 */
		private Map<String, Object> buildRequiredArguments(DatabaseLayerLogger.LogEntry entry) {
			String message = entry?.toMessage();
			// Nebula v4.14.10 through v4.15.x read tags as a List<String>
			List<String> tags = new List<String>{ 'apex-database-layer' };
			return new Map<String, Object>{
				'loggingLevel' => entry?.level?.name(),
				'message' => message,
				'tags' => tags
			};
		}

		/**
		 * @description Tells a CallableLogger to ignore the framework's classes in each entry's origin
		 * Without one, warns that the logger won't log
		 * @param nebulaCallable Nebula's CallableLogger, or null
		 */
		private void connect(System.Callable nebulaCallable) {
			this.nebulaCallable = nebulaCallable;
			this.canAttachDatabaseResults = this.ignoreOrigins();
			this.warnAboutMissingNebula();
		}

		/**
		 * @description Finds Nebula's CallableLogger: managed installs use the Nebula namespace, unlocked ones none
		 * @return A new CallableLogger, or null when Nebula isn't installed
		 */
		private System.Callable findNebulaLogger() {
			// An empty namespace, since the managed package's Type.forName('CallableLogger') can't see local classes
			Type callableType = Type.forName('Nebula', 'CallableLogger') ?? Type.forName('', 'CallableLogger');
			Object logger = callableType?.newInstance();
			return (logger instanceof System.Callable) ? (System.Callable) logger : null;
		}

		/**
		 * @description Tells Nebula to ignore each framework class in entry origins
		 * Versions without ignoreOrigin return isSuccess false for it, and also lack databaseResultList
		 * @return Whether Nebula is installed and has the ignoreOrigin action
		 */
		private Boolean ignoreOrigins() {
			List<System.Type> origins = new List<System.Type>{
				DatabaseLayer.class,
				DatabaseLayerLogger.class,
				Dml.class,
				Emails.class,
				MockDml.class,
				MockEmails.class,
				MockRecord.class,
				MockSoql.class,
				Soql.class
			};
			Iterator<System.Type> remainingOrigins = origins?.iterator();
			Boolean isSupported = true;
			// Stops at the first failure, since each one costs a caught exception inside Nebula
			while (isSupported && remainingOrigins?.hasNext() == true) {
				System.Type origin = remainingOrigins?.next();
				isSupported = this.ignoreOrigin(origin);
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
			Map<String, Object> outputsByName = (Map<String, Object>) output;
			return outputsByName?.get('isSuccess') == true;
		}

		/** @description Warns with System.debug that Nebula isn't installed, since there's no Nebula to write it to */
		private void warnAboutMissingNebula() {
			if (this.nebulaCallable == null) {
				String source = DatabaseLayerLogger.Nebula.class.getName();
				String message = source + ': Nebula Logger isn\'t installed, so this plugin won\'t log anything';
				System.debug(System.LoggingLevel.WARN, message);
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

	/** @description One entry from a built-in logger: its level, its message's parts, and what a logger may attach */
	private class LogEntry {
		/** @description The entry's level */
		public final System.LoggingLevel level;
		/** @description The parts of the entry's message */
		public final List<String> lines;
		/** @description The records the operation read or changed, or null */
		public List<SObject> records;
		/** @description The Database.*Results a DML operation returned, or null */
		public List<Object> databaseResults;
		/** @description The exception a failed operation threw, or null */
		public Exception error;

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
		 * @description Adds a failed operation's exception to the entry, and to its message
		 * @param error The exception the operation threw
		 */
		private void addError(Exception error) {
			String errorMessage = error?.toString();
			this.lines?.add(errorMessage);
			this.error = error;
		}

		/**
		 * @description Records become the entry's records; other results, ex: a count, go in its message
		 * @param results The operation's results
		 */
		private void addQueryResults(Object results) {
			if (results instanceof List<SObject>) {
				this.records = (List<SObject>) results;
			} else {
				// String.valueOf, since cursors and query locators can't be serialized
				String serializedResults = String.valueOf(results);
				this.lines?.add('Results:\n' + serializedResults);
			}
		}

		/**
		 * @description Adds a serialized value to the entry's message, when there is one
		 * @param label The value's label, ex: Results
		 * @param value The value to serialize, or null
		 */
		private void addSerialized(String label, Object value) {
			if (value != null) {
				String serialized = JSON.serialize(value);
				this.lines?.add(label + ':\n' + serialized);
			}
		}

		/**
		 * @description Joins the parts of the entry's message
		 * @return The message
		 */
		private String toMessage() {
			return String.join(this.lines, '\n---\n');
		}
	}
}
