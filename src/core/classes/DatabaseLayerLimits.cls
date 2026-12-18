/**
 * @description Checks a governor limit before an operation spends it, and throws a catchable
 * {@link DatabaseLayer.LimitException} where the platform would throw an uncatchable System.LimitException.
 * Tests extend it to report a spent budget.
 */
public virtual class DatabaseLayerLimits {
	// **** PUBLIC **** //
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
	 * @description Checks that one more cursor fetch fits the budget. Each fetch also spends a SOQL query.
	 * @throws DatabaseLayer.LimitException When the fetch or its query would exceed the limit
	 */
	public void checkFetch() {
		this.checkQueries();
		Integer fetchCalls = this.getFetchCallsOnApexCursor() + 1;
		Integer maxFetchCalls = System.Limits.getLimitFetchCallsOnApexCursor();
		this.checkLimit('fetch calls on Apex cursors', fetchCalls, maxFetchCalls);
	}

	/**
	 * @description Checks that one more SOQL query fits the budget
	 * @throws DatabaseLayer.LimitException When the query would exceed the limit
	 */
	public void checkQueries() {
		Integer queries = this.getQueries() + 1;
		Integer maxQueries = System.Limits.getLimitQueries();
		this.checkLimit('SOQL queries', queries, maxQueries);
	}

	// **** PRIVATE **** //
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
