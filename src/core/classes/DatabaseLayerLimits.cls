/**
 * @description The governor limits DatabaseLayer checks before each operation, ex: DatabaseLayer.Limits.QUERIES
 * Each check throws a catchable DatabaseLayer.LimitException, before the platform would throw a System.LimitException
 * Checks only read usage: the platform records real usage, and the mocks record simulated usage
 */
global class DatabaseLayerLimits {
	// **** MEMBERS **** //
	/**
	 * @description Each limit's simulated usage, which MockDatabase.Limits sets and the mocks add to
	 * Null, so checks read the platform's usage, until a test turns on simulation; only tests can write it
	 */
	@TestVisible
	private static DatabaseLayerLimits.Usage simulatedUsage;

	// **** PUBLIC **** //
	/** @description Aggregate queries, which each subquery spends */
	global final DatabaseLayerLimits.GovernorLimit AGGREGATE_QUERIES;
	/** @description DML rows, which each DML statement spends per record */
	global final DatabaseLayerLimits.GovernorLimit DML_ROWS;
	/** @description DML statements, which each DML operation, savepoint, savepoint release, and rollback spends */
	global final DatabaseLayerLimits.GovernorLimit DML_STATEMENTS;
	/** @description Email invocations, which each send spends */
	global final DatabaseLayerLimits.GovernorLimit EMAIL_INVOCATIONS;
	/** @description Fetch calls on Apex cursors, which each cursor fetch spends */
	global final DatabaseLayerLimits.GovernorLimit FETCH_CALLS_ON_APEX_CURSOR;
	/** @description SOQL queries, which each query, cursor fetch, and email template render spends */
	global final DatabaseLayerLimits.GovernorLimit QUERIES;
	/** @description Query rows, which each cursor fetch spends per row */
	global final DatabaseLayerLimits.GovernorLimit QUERY_ROWS;

	/**
	 * @description Takes the factory, which only DatabaseLayer has, so callers go through DatabaseLayer.Limits
	 * @param factory The DatabaseLayer factory instance
	 */
	public DatabaseLayerLimits(DatabaseLayer factory) {
		this.AGGREGATE_QUERIES = new DatabaseLayerLimits.GovernorLimit(
			'aggregate queries',
			DatabaseLayerLimits.Kind.AGGREGATE_QUERIES
		);
		this.DML_ROWS = new DatabaseLayerLimits.GovernorLimit('DML rows', DatabaseLayerLimits.Kind.DML_ROWS);
		this.DML_STATEMENTS = new DatabaseLayerLimits.GovernorLimit(
			'DML statements',
			DatabaseLayerLimits.Kind.DML_STATEMENTS
		);
		this.EMAIL_INVOCATIONS = new DatabaseLayerLimits.GovernorLimit(
			'Email Invocations',
			DatabaseLayerLimits.Kind.EMAIL_INVOCATIONS
		);
		this.FETCH_CALLS_ON_APEX_CURSOR = new DatabaseLayerLimits.GovernorLimit(
			'fetch calls on Apex cursors',
			DatabaseLayerLimits.Kind.FETCH_CALLS_ON_APEX_CURSOR
		);
		this.QUERIES = new DatabaseLayerLimits.GovernorLimit('SOQL queries', DatabaseLayerLimits.Kind.QUERIES);
		this.QUERY_ROWS = new DatabaseLayerLimits.GovernorLimit('query rows', DatabaseLayerLimits.Kind.QUERY_ROWS);
	}

	/**
	 * @description Checks every limit an operation spends, before it runs
	 * @param costs How much of each limit the operation spends, ex: 1 DML statement and 200 DML rows
	 * @throws DatabaseLayer.LimitException When the operation would exceed a limit
	 */
	public void check(DatabaseLayerLimits.Usage costs) {
		for (DatabaseLayerLimits.GovernorLimit governorLimit : costs?.getLimits()) {
			Integer amount = costs?.get(governorLimit);
			governorLimit?.check(amount);
		}
	}

	// **** PRIVATE **** //
	/**
	 * @description Adds a mocked operation's costs to the simulated usage, while a test simulates limits
	 * Test-only, so production code can't change the usage that checks read
	 * @param costs How much of each limit the operation spent
	 */
	@TestVisible
	private static void record(DatabaseLayerLimits.Usage costs) {
		if (DatabaseLayerLimits.simulatedUsage != null) {
			for (DatabaseLayerLimits.GovernorLimit governorLimit : costs?.getLimits()) {
				Integer usage = governorLimit?.getUsage() + costs?.get(governorLimit);
				DatabaseLayerLimits.simulatedUsage?.put(governorLimit, usage);
			}
		}
	}

	// **** INNER TYPES **** //
	/** @description One governor limit, which callers check before an operation spends it, ex: DatabaseLayer.Limits.QUERIES */
	global class GovernorLimit {
		/** @description The limit's name, as the platform's System.LimitException message words it */
		private final String name;
		/** @description Which System.Limits methods read this limit */
		private final DatabaseLayerLimits.Kind kind;

		/**
		 * @description Private, so the only limits are DatabaseLayer.Limits' members
		 * @param name The limit's name, ex: SOQL queries
		 * @param kind Which System.Limits methods read this limit
		 */
		private GovernorLimit(String name, DatabaseLayerLimits.Kind kind) {
			this.name = name;
			this.kind = kind;
		}

		/**
		 * @description Checks that an operation's spend of this limit fits the budget
		 * @param amount How much of the limit the operation spends
		 * @throws DatabaseLayer.LimitException When the operation would exceed the limit
		 */
		public void check(Integer amount) {
			Integer usage = this.getUsage() + amount;
			Integer maximum = this.getMaximum();
			if (usage > maximum) {
				this.throwLimitException(usage);
			}
		}

		/**
		 * @description How much of this limit the transaction has spent
		 * @return The simulated usage while a test simulates limits, else the platform's, ex: System.Limits.getQueries()
		 */
		global Integer getUsage() {
			return (DatabaseLayerLimits.simulatedUsage != null) ? this.getSimulatedUsage() : this.getPlatformUsage();
		}

		/**
		 * @description The most of this limit the transaction can spend
		 * @return The platform's limit, ex: System.Limits.getLimitQueries()
		 */
		private Integer getMaximum() {
			if (this.kind == DatabaseLayerLimits.Kind.AGGREGATE_QUERIES) {
				return System.Limits.getLimitAggregateQueries();
			} else if (this.kind == DatabaseLayerLimits.Kind.DML_ROWS) {
				return System.Limits.getLimitDmlRows();
			} else if (this.kind == DatabaseLayerLimits.Kind.DML_STATEMENTS) {
				return System.Limits.getLimitDmlStatements();
			} else if (this.kind == DatabaseLayerLimits.Kind.EMAIL_INVOCATIONS) {
				return System.Limits.getLimitEmailInvocations();
			} else if (this.kind == DatabaseLayerLimits.Kind.FETCH_CALLS_ON_APEX_CURSOR) {
				return System.Limits.getLimitFetchCallsOnApexCursor();
			} else if (this.kind == DatabaseLayerLimits.Kind.QUERIES) {
				return System.Limits.getLimitQueries();
			} else {
				return System.Limits.getLimitQueryRows();
			}
		}

		/**
		 * @description How much of this limit the mocks have recorded, or a test set
		 * @return The simulated usage, or 0 if nothing spent it
		 */
		private Integer getSimulatedUsage() {
			return DatabaseLayerLimits.simulatedUsage?.get(this);
		}

		/**
		 * @description How much of this limit the platform has recorded
		 * @return The platform's usage, ex: System.Limits.getQueries()
		 */
		private Integer getPlatformUsage() {
			if (this.kind == DatabaseLayerLimits.Kind.AGGREGATE_QUERIES) {
				return System.Limits.getAggregateQueries();
			} else if (this.kind == DatabaseLayerLimits.Kind.DML_ROWS) {
				return System.Limits.getDmlRows();
			} else if (this.kind == DatabaseLayerLimits.Kind.DML_STATEMENTS) {
				return System.Limits.getDmlStatements();
			} else if (this.kind == DatabaseLayerLimits.Kind.EMAIL_INVOCATIONS) {
				return System.Limits.getEmailInvocations();
			} else if (this.kind == DatabaseLayerLimits.Kind.FETCH_CALLS_ON_APEX_CURSOR) {
				return System.Limits.getFetchCallsOnApexCursor();
			} else if (this.kind == DatabaseLayerLimits.Kind.QUERIES) {
				return System.Limits.getQueries();
			} else {
				return System.Limits.getQueryRows();
			}
		}

		/**
		 * @description Throws with the platform's wording, ex: "Too many SOQL queries: 101"
		 * @param usage The usage the operation would reach
		 * @throws DatabaseLayer.LimitException Always
		 */
		private void throwLimitException(Integer usage) {
			String message = 'Too many ' + this.name + ': ' + usage;
			DatabaseLayer.LimitException error = new DatabaseLayer.LimitException(message);
			throw error;
		}
	}

	/**
	 * @description How much of each limit something spends or has spent: an operation's costs, or simulated usage
	 * Ex: new DatabaseLayerLimits.Usage().put(DatabaseLayer.Limits.QUERIES, 1)
	 */
	public class Usage {
		/** @description Each limit's amount */
		private final Map<DatabaseLayerLimits.GovernorLimit, Integer> amounts;

		/** @description Starts with no amounts, so every limit reads 0 */
		public Usage() {
			this.amounts = new Map<DatabaseLayerLimits.GovernorLimit, Integer>{};
		}

		/**
		 * @description Sets a limit's amount
		 * @param governorLimit The limit, ex: DatabaseLayer.Limits.QUERIES
		 * @param amount The amount, or null for 0
		 * @return This, to chain calls
		 */
		public DatabaseLayerLimits.Usage put(DatabaseLayerLimits.GovernorLimit governorLimit, Integer amount) {
			this.amounts?.put(governorLimit, amount ?? 0);
			return this;
		}

		/**
		 * @description A limit's amount
		 * @param governorLimit The limit, ex: DatabaseLayer.Limits.QUERIES
		 * @return The amount, or 0 if never put
		 */
		public Integer get(DatabaseLayerLimits.GovernorLimit governorLimit) {
			return this.amounts?.get(governorLimit) ?? 0;
		}

		/**
		 * @description The limits that have an amount
		 * @return The limits, in no particular order
		 */
		public Set<DatabaseLayerLimits.GovernorLimit> getLimits() {
			return this.amounts?.keySet();
		}
	}

	/**
	 * @description Which System.Limits methods read each limit
	 * Each if/else chain's final else reads QUERY_ROWS, so a new value needs its own branch in both chains
	 */
	private enum Kind {
		AGGREGATE_QUERIES,
		DML_ROWS,
		DML_STATEMENTS,
		EMAIL_INVOCATIONS,
		FETCH_CALLS_ON_APEX_CURSOR,
		QUERIES,
		QUERY_ROWS
	}
}
