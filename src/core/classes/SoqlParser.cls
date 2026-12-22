/** @description Parses SOQL text onto a {@link Soql.Builder}, so callers can start from a query and keep building it */
public class SoqlParser {
	// **** CONSTANTS **** //
	/** @description Shared OperatorLexer instance for resolving SOQL operator tokens */
	private static final SoqlParser.OperatorLexer OPERATOR_LEXER = new SoqlParser.OperatorLexer();
	/** @description Shared QuoteDetector instance for finding string-literal boundaries */
	private static final SoqlParser.QuoteDetector QUOTE_DETECTOR = new SoqlParser.QuoteDetector();
	/** @description Shared ValueParser instance for converting raw SOQL value tokens to Apex types */
	private static final SoqlParser.ValueParser VALUE_PARSER = new SoqlParser.ValueParser();
	/** @description SOQL keyword string for the ALL ROWS clause */
	private static final String ALL_ROWS_KEYWORD = 'ALL ROWS';
	/** @description SOQL keyword string for the FOR clause */
	private static final String FOR_KEYWORD = 'FOR';
	/** @description SOQL keyword string for the FROM clause */
	private static final String FROM_KEYWORD = 'FROM';
	/** @description SOQL keyword string for the GROUP BY clause */
	private static final String GROUP_BY_KEYWORD = 'GROUP BY';
	/** @description SOQL keyword string for the HAVING clause */
	private static final String HAVING_KEYWORD = 'HAVING';
	/** @description SOQL keyword string for the LIMIT clause */
	private static final String LIMIT_KEYWORD = 'LIMIT';
	/** @description SOQL keyword string for the OFFSET clause */
	private static final String OFFSET_KEYWORD = 'OFFSET';
	/** @description SOQL keyword string for the ORDER BY clause */
	private static final String ORDER_BY_KEYWORD = 'ORDER BY';
	/** @description SOQL keyword string for the SELECT clause */
	private static final String SELECT_KEYWORD = 'SELECT';
	/** @description SOQL keyword string for the USING SCOPE clause */
	private static final String USING_SCOPE_KEYWORD = 'USING SCOPE';
	/** @description SOQL keyword string for the WHERE clause */
	private static final String WHERE_KEYWORD = 'WHERE';
	/** @description SOQL keyword string for the WITH clause */
	private static final String WITH_KEYWORD = 'WITH';
	/** @description Ordered list of all recognized SOQL keywords used for clause position detection */
	private static final List<String> ALL_KEYWORDS = new List<String>{
		SELECT_KEYWORD,
		FROM_KEYWORD,
		WHERE_KEYWORD,
		GROUP_BY_KEYWORD,
		HAVING_KEYWORD,
		ORDER_BY_KEYWORD,
		LIMIT_KEYWORD,
		OFFSET_KEYWORD,
		USING_SCOPE_KEYWORD,
		WITH_KEYWORD,
		FOR_KEYWORD,
		ALL_ROWS_KEYWORD
	};
	/** @description SOQL operators in matching order: longer and multi-word ones first, so `NOT IN` isn't `IN` */
	private static final List<String> OPERATOR_PRECEDENCE = new List<String>{
		'NOT IN',
		'NOT LIKE',
		'!=',
		'>=',
		'<=',
		'>',
		'<',
		'=',
		'IN',
		'LIKE'
	};
	/** @description Maps each non-LIKE operator symbol to its {@link Soql.Operator}; LIKE resolves separately */
	private static final Map<String, Soql.Operator> OPERATORS_BY_SYMBOL = new Map<String, Soql.Operator>{
		'!=' => Soql.NOT_EQUALS,
		'<' => Soql.LESS_THAN,
		'<=' => Soql.LESS_OR_EQUAL,
		'=' => Soql.EQUALS,
		'>' => Soql.GREATER_THAN,
		'>=' => Soql.GREATER_OR_EQUAL,
		'IN' => Soql.IN_COLLECTION,
		'NOT IN' => Soql.NOT_IN_COLLECTION
	};
	/** @description Character code of a single quote, which opens and closes string literals */
	private static final Integer SINGLE_QUOTE = '\''.charAt(0);
	/** @description Character code of a backslash, which escapes the character after it */
	private static final Integer BACKSLASH = '\\'.charAt(0);
	/** @description Character code of an opening parenthesis */
	private static final Integer OPEN_PARENTHESIS = '('.charAt(0);
	/** @description Character code of a closing parenthesis */
	private static final Integer CLOSE_PARENTHESIS = ')'.charAt(0);
	/** @description How each parenthesis outside a string literal changes the nesting depth */
	private static final Map<Integer, Integer> DEPTH_CHANGES_BY_CHARACTER = new Map<Integer, Integer>{
		OPEN_PARENTHESIS => 1,
		CLOSE_PARENTHESIS => -1
	};

	// **** PUBLIC **** //
	/**
	 * @description Parses a SOQL query string and applies the parsed clauses to the given builder
	 * @param builder The {@link Soql.Builder} to populate with parsed clauses
	 * @param queryString The SOQL query string to parse
	 * @throws System.QueryException If the query can't be parsed
	 */
	public void parse(Soql.Builder builder, String queryString) {
		try {
			Map<String, Integer> positionsByKeyword = new SoqlParser.Scanner(queryString)?.scan();
			SoqlParser.ParseContext context = new SoqlParser.ParseContext(queryString, positionsByKeyword);
			this.applyParsers(builder, context);
		} catch (Exception error) {
			String message = 'Invalid query: ' + queryString + '\n' + error + '\n' + error?.getStackTraceString();
			System.QueryException queryError = new System.QueryException(message);
			throw queryError;
		}
	}

	// **** PRIVATE **** //
	/**
	 * @description Dispatches each SOQL clause to its corresponding parse method
	 * @param builder The {@link Soql.Builder} to populate
	 * @param context The {@link SoqlParser.ParseContext} containing the query string and keyword positions
	 */
	private void applyParsers(Soql.Builder builder, SoqlParser.ParseContext context) {
		String selectClause = this.extractClause(context, SELECT_KEYWORD);
		this.parseSelect(builder, selectClause);
		String fromClause = this.extractClause(context, FROM_KEYWORD);
		this.parseFrom(builder, fromClause);
		String whereClause = this.extractClause(context, WHERE_KEYWORD);
		this.parseWhere(builder, whereClause);
		String groupByClause = this.extractClause(context, GROUP_BY_KEYWORD);
		this.parseGroupBy(builder, groupByClause);
		String havingClause = this.extractClause(context, HAVING_KEYWORD);
		this.parseHaving(builder, havingClause);
		String orderByClause = this.extractClause(context, ORDER_BY_KEYWORD);
		this.parseOrderBy(builder, orderByClause);
		String limitClause = this.extractClause(context, LIMIT_KEYWORD);
		this.parseLimit(builder, limitClause);
		String offsetClause = this.extractClause(context, OFFSET_KEYWORD);
		this.parseOffset(builder, offsetClause);
		String usingScopeClause = this.extractClause(context, USING_SCOPE_KEYWORD);
		this.parseUsingScope(builder, usingScopeClause);
		String withClause = this.extractClause(context, WITH_KEYWORD);
		this.parseWith(builder, withClause);
		String forClause = this.extractClause(context, FOR_KEYWORD);
		this.parseFor(builder, forClause);
		if (context?.positionsByKeyword?.containsKey(ALL_ROWS_KEYWORD) == true) {
			this.parseAllRows(builder);
		}
	}

	/**
	 * @description Builds an {@link Soql.Aggregation} from a function call token, ex: {@code COUNT(Id) total}
	 * @param token The raw aggregation token
	 * @return The constructed {@link Soql.Aggregation}
	 */
	private Soql.Aggregation buildAggregation(String token) {
		String upperCaseToken = token?.toUpperCase();
		Integer openIndex = upperCaseToken?.indexOf('(');
		Integer closeIndex = this.findMatchingParenthesis(token, openIndex);
		String functionName = upperCaseToken?.substring(0, openIndex)?.trim();
		Soql.Function aggregateFunction = this.getFunctionByName(functionName);
		String fieldName = token?.substring(openIndex + 1, closeIndex)?.trim();
		Soql.Aggregation aggregation = new Soql.Aggregation(aggregateFunction, fieldName);
		String alias = token?.substring(closeIndex + 1)?.trim();
		aggregation?.withAlias(alias);
		return aggregation;
	}

	/**
	 * @description Extracts the text between {@code keyword} and the next keyword, without the keyword itself
	 * @param context The {@link SoqlParser.ParseContext} holding the query and positions
	 * @param keyword The keyword whose clause content to extract
	 * @return The trimmed clause text, or an empty string if the keyword is absent
	 */
	private String extractClause(SoqlParser.ParseContext context, String keyword) {
		Integer keywordPosition = context?.positionsByKeyword?.get(keyword);
		if (keywordPosition != null) {
			Integer clauseStart = keywordPosition + keyword?.length();
			Integer clauseEnd = this.getClauseEnd(context, keywordPosition);
			return context?.queryString?.substring(clauseStart, clauseEnd)?.trim();
		} else {
			return '';
		}
	}

	/**
	 * @description Returns where a clause ends: the start of the next keyword, or the end of the query if none
	 * @param context The {@link SoqlParser.ParseContext} containing query and positions
	 * @param keywordPosition The position of the keyword that starts the clause
	 * @return The character index at which the clause ends
	 */
	private Integer getClauseEnd(SoqlParser.ParseContext context, Integer keywordPosition) {
		Integer clauseEnd = context?.queryString?.length();
		for (Integer position : context?.positionsByKeyword?.values()) {
			clauseEnd = this.narrowClauseEnd(keywordPosition, clauseEnd, position);
		}
		return clauseEnd;
	}

	/**
	 * @description Moves a clause's end back to another keyword that starts inside the clause
	 * @param keywordPosition The position of the keyword that starts the clause
	 * @param clauseEnd The clause's end so far
	 * @param position The position of another keyword in the query
	 * @return The other keyword's position if it falls inside the clause, else the end so far
	 */
	private Integer narrowClauseEnd(Integer keywordPosition, Integer clauseEnd, Integer position) {
		Boolean isInsideClause = position > keywordPosition && position < clauseEnd;
		return isInsideClause ? position : clauseEnd;
	}

	/**
	 * @description Finds the parenthesis that closes the one at {@code openIndex}, skipping nested pairs and literals
	 * @param text The string to search
	 * @param openIndex The index of the opening parenthesis
	 * @return The index of the matching closing parenthesis, or the string length if none found
	 */
	@TestVisible
	private Integer findMatchingParenthesis(String text, Integer openIndex) {
		SoqlParser.TopLevelTracker tracker = new SoqlParser.TopLevelTracker();
		Integer closeIndex;
		for (Integer index = openIndex; closeIndex == null && index < text?.length(); index++) {
			closeIndex = tracker?.trackCharacter(text, index) ? index : null;
		}
		return closeIndex ?? text?.length();
	}

	/**
	 * @description Resolves a function name string to its {@link Soql.Function} enum value
	 * @param name The uppercase function name (e.g. COUNT, SUM)
	 * @return The matching {@link Soql.Function}
	 * @throws System.NoSuchElementException If the name isn't a SOQL function
	 */
	private Soql.Function getFunctionByName(String name) {
		try {
			return Soql.Function.valueOf(name);
		} catch (Exception error) {
			System.NoSuchElementException lookupError = new System.NoSuchElementException(
				'Invalid SOQL Function: ' + name
			);
			throw lookupError;
		}
	}

	/**
	 * @description Resolves a scope name string to its {@link Soql.Scope} enum value
	 * @param name The uppercase scope name (e.g. MINE, TEAM)
	 * @return The matching {@link Soql.Scope}
	 * @throws System.NoSuchElementException If the name isn't a SOQL scope
	 */
	private Soql.Scope getScopeByName(String name) {
		try {
			return Soql.Scope.valueOf(name);
		} catch (Exception error) {
			System.NoSuchElementException lookupError = new System.NoSuchElementException(
				'Invalid SOQL Scope: ' + name
			);
			throw lookupError;
		}
	}

	/**
	 * @description Returns true if {@code token} is an aggregation function call, ex: {@code COUNT(Id)}
	 * @param token The SELECT item token to inspect
	 * @return True if the token begins with a known aggregate function name followed by {@code (}
	 */
	private Boolean isAggregation(String token) {
		String upperCaseToken = token?.toUpperCase();
		Integer openIndex = upperCaseToken?.indexOf('(');
		if (openIndex > 0) {
			String functionName = upperCaseToken?.substring(0, openIndex)?.trim();
			return this.isFunctionName(functionName);
		} else {
			return false;
		}
	}

	/**
	 * @description Returns true if {@code name} is a {@link Soql.Function}, ex: {@code COUNT}
	 * @param name The uppercase name to test
	 * @return True if the name resolves to a function
	 */
	private Boolean isFunctionName(String name) {
		try {
			return this.getFunctionByName(name) != null;
		} catch (System.NoSuchElementException error) {
			return false;
		}
	}

	/**
	 * @description Returns true if {@code index} falls outside {@code text} or on whitespace, ex: a space or newline
	 * A keyword or operator next to a boundary stands alone rather than being part of a longer word
	 * @param text The string to inspect
	 * @param index The character index just before or just after a candidate token
	 * @return True if the index is a token boundary
	 */
	private static Boolean isTokenBoundary(String text, Integer index) {
		return index < 0 || index >= text?.length() || text?.substring(index, index + 1)?.isWhitespace() == true;
	}

	/**
	 * @description Combines parsed criteria under one logic type; a single criteria needs no wrapper
	 * @param parts The parsed criteria, in query order
	 * @param logicType The logic type joining them, ex: ALL_CONDITIONS for AND
	 * @return The single criteria, or a {@link Soql.ConditionalLogic} holding all of them
	 */
	private Soql.Criteria joinCriteria(List<Soql.Criteria> parts, Soql.LogicType logicType) {
		if (parts?.size() == 1) {
			return parts?.get(0);
		} else {
			return new Soql.ConditionalLogic()?.setLogicType(logicType)?.addCondition(parts);
		}
	}

	/**
	 * @description Sets the ALL ROWS clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 */
	private void parseAllRows(Soql.Builder builder) {
		builder?.setUsage(Soql.Usage.ALL_ROWS);
	}

	/**
	 * @description Adds an aggregation SELECT item to the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param token The raw aggregation token
	 */
	private void parseAggregation(Soql.Builder builder, String token) {
		Soql.Aggregation aggregation = this.buildAggregation(token);
		builder?.addSelect(aggregation);
	}

	/**
	 * @description Splits {@code expression} on top-level AND tokens and returns a parsed {@link Soql.Criteria} tree
	 * @param expression The AND expression to parse
	 * @return A single {@link Soql.Condition} or a {@link Soql.ConditionalLogic} with ALL_CONDITIONS
	 */
	private Soql.Criteria parseAndExpression(String expression) {
		List<Soql.Criteria> factors = this.parseFactors(expression);
		return this.joinCriteria(factors, Soql.LogicType.ALL_CONDITIONS);
	}

	/**
	 * @description Parses a single WHERE/HAVING condition of the form {@code field operator value}
	 * @param conditionText The condition to parse
	 * @return A {@link Soql.Condition}, or one comparing the whole text to null if it has no operator
	 */
	@TestVisible
	private Soql.Condition parseCondition(String conditionText) {
		Soql.Condition condition;
		for (String operatorSymbol : OPERATOR_PRECEDENCE) {
			// ?? short-circuits, so the first operator that matches wins and the rest aren't tried
			condition = condition ?? this.parseConditionWithOperator(conditionText, operatorSymbol);
		}
		return condition ?? new Soql.Condition(conditionText, Soql.EQUALS, null);
	}

	/**
	 * @description Splits a condition at the first top-level {@code operatorSymbol}, then builds it
	 * @param conditionText The condition to parse
	 * @param operatorSymbol The operator to split on, ex: {@code !=}
	 * @return The parsed {@link Soql.Condition}, or null if the operator isn't in the condition
	 */
	private Soql.Condition parseConditionWithOperator(String conditionText, String operatorSymbol) {
		Integer operatorPosition = OPERATOR_LEXER?.findPosition(conditionText, operatorSymbol);
		if (operatorPosition >= 0) {
			String fieldName = conditionText?.substring(0, operatorPosition)?.trim();
			String rawValue = conditionText?.substring(operatorPosition + operatorSymbol?.length())?.trim();
			return this.buildCondition(fieldName, operatorSymbol, rawValue);
		} else {
			return null;
		}
	}

	/**
	 * @description Builds a condition from its parts; LIKE resolves its operator from the pattern
	 * @param fieldName The field name being compared
	 * @param operatorSymbol The operator symbol, ex: {@code =} or {@code LIKE}
	 * @param rawValue The raw value token from the query string
	 * @return The {@link Soql.Condition}
	 */
	private Soql.Condition buildCondition(String fieldName, String operatorSymbol, String rawValue) {
		if (operatorSymbol == 'LIKE' || operatorSymbol == 'NOT LIKE') {
			return this.parseLikeCondition(fieldName, operatorSymbol, rawValue);
		} else {
			Soql.Operator operator = OPERATORS_BY_SYMBOL?.get(operatorSymbol);
			Object value = this.parseValue(rawValue);
			return new Soql.Condition(fieldName, operator, value);
		}
	}

	/**
	 * @description Maps a simple wildcard pattern to a semantic operator, ex: {@link Soql.CONTAINS}
	 * Any other pattern falls back to {@link SoqlParser.RawLikeOperator}
	 * @param fieldName The field name being compared
	 * @param operatorSymbol The operator symbol ('LIKE' or 'NOT LIKE')
	 * @param rawValue The raw value token from the query string
	 * @return A {@link Soql.Condition} with the appropriate operator and stripped value
	 */
	private Soql.Condition parseLikeCondition(String fieldName, String operatorSymbol, String rawValue) {
		Object parsedPattern = VALUE_PARSER?.parsePattern(rawValue);
		String pattern = (parsedPattern instanceof String) ? (String) parsedPattern : null;
		Soql.Operator wildcardOperator = this.getWildcardOperator(pattern, operatorSymbol);
		if (wildcardOperator != null) {
			String body = pattern?.removeStart('%')?.removeEnd('%');
			return new Soql.Condition(fieldName, wildcardOperator, body);
		} else {
			Soql.Operator rawOperator = new SoqlParser.RawLikeOperator(operatorSymbol);
			Object value = VALUE_PARSER?.parse(rawValue);
			return new Soql.Condition(fieldName, rawOperator, value);
		}
	}

	/**
	 * @description Maps a pattern with only leading or trailing wildcards to its semantic operator
	 * @param pattern The unquoted LIKE pattern, or null if the value isn't a string literal
	 * @param operatorSymbol The operator symbol ('LIKE' or 'NOT LIKE')
	 * @return The operator, ex: {@link Soql.STARTS_WITH} for {@code abc%}, or null if the pattern needs a raw LIKE
	 */
	private Soql.Operator getWildcardOperator(String pattern, String operatorSymbol) {
		Boolean isSimple = this.isSimplePattern(pattern);
		Boolean hasLeadingWildcard = isSimple && pattern?.startsWith('%') == true;
		Boolean hasTrailingWildcard = isSimple && pattern?.endsWith('%') == true;
		Boolean isNegated = operatorSymbol == 'NOT LIKE';
		if (hasLeadingWildcard && hasTrailingWildcard) {
			return isNegated ? Soql.NOT_CONTAINS : Soql.CONTAINS;
		} else if (hasTrailingWildcard) {
			return isNegated ? Soql.NOT_STARTS_WITH : Soql.STARTS_WITH;
		} else if (hasLeadingWildcard) {
			return isNegated ? Soql.NOT_ENDS_WITH : Soql.ENDS_WITH;
		} else {
			return null;
		}
	}

	/**
	 * @description Returns true if a semantic LIKE operator can render the pattern's body unchanged
	 * @param pattern The unquoted LIKE pattern, or null if the value isn't a string literal
	 * @return True if the body, without its outer wildcards, has no wildcard, escape, or leading {@code :}
	 */
	private Boolean isSimplePattern(String pattern) {
		String body = pattern?.removeStart('%')?.removeEnd('%');
		// Semantic operators escape the body, so a wildcard or escape in it only keeps its meaning in a raw pattern;
		// a body that starts with `:` would render as a bind
		return body?.containsNone('%_\\') == true && body?.startsWith(':') == false;
	}

	/**
	 * @description Wraps a WHERE/HAVING expression in an AND group, so a condition added later narrows the results
	 * A top-level OR becomes the group's single child rather than the group itself
	 * @param expression The expression to wrap
	 * @return A {@link Soql.ConditionalLogic} with ALL_CONDITIONS containing the parsed criteria
	 */
	private Soql.ConditionalLogic parseCriteriaLogic(String expression) {
		Boolean hasTopLevelOr = this.splitOnTopLevelDelimiter(expression, ' OR ')?.size() > 1;
		List<Soql.Criteria> children = hasTopLevelOr ? this.parseOrGroup(expression) : this.parseFactors(expression);
		return new Soql.ConditionalLogic()?.addCondition(children);
	}

	/**
	 * @description Recursively parses a WHERE/HAVING expression, handling OR at the top level
	 * @param expression The expression to parse
	 * @return A {@link Soql.Criteria} tree
	 */
	private Soql.Criteria parseExpression(String expression) {
		List<Soql.Criteria> andExpressions = this.parseAndExpressions(expression);
		return this.joinCriteria(andExpressions, Soql.LogicType.ANY_CONDITIONS);
	}

	/**
	 * @description Splits {@code expression} on top-level OR tokens and parses each AND expression
	 * @param expression The OR expression to parse
	 * @return The parsed AND expressions, in query order
	 */
	private List<Soql.Criteria> parseAndExpressions(String expression) {
		List<Soql.Criteria> andExpressions = new List<Soql.Criteria>{};
		for (String part : this.splitOnTopLevelDelimiter(expression, ' OR ')) {
			Soql.Criteria andExpression = this.parseAndExpression(part);
			andExpressions?.add(andExpression);
		}
		return andExpressions;
	}

	/**
	 * @description Splits {@code expression} on top-level AND tokens and parses each factor
	 * @param expression The AND expression to parse
	 * @return The parsed factors, in query order
	 */
	private List<Soql.Criteria> parseFactors(String expression) {
		List<Soql.Criteria> factors = new List<Soql.Criteria>{};
		for (String part : this.splitOnTopLevelDelimiter(expression, ' AND ')) {
			Soql.Criteria factor = this.parseFactor(part);
			factors?.add(factor);
		}
		return factors;
	}

	/**
	 * @description Parses an expression with a top-level OR into a list holding just its OR group
	 * @param expression The OR expression to parse
	 * @return A single-item list holding the {@link Soql.ConditionalLogic} with ANY_CONDITIONS
	 */
	private List<Soql.Criteria> parseOrGroup(String expression) {
		Soql.Criteria orGroup = this.parseExpression(expression);
		return new List<Soql.Criteria>{ orGroup };
	}

	/**
	 * @description Parses a single term: either a parenthesized sub-expression or a leaf condition
	 * @param factor The term to parse
	 * @return A {@link Soql.Criteria}
	 */
	private Soql.Criteria parseFactor(String factor) {
		String trimmedFactor = factor?.trim();
		Integer lastIndex = (trimmedFactor?.length() ?? 0) - 1;
		Integer closeIndex = this.findMatchingParenthesis(trimmedFactor, 0);
		Boolean isWrapped = trimmedFactor?.startsWith('(') == true && closeIndex == lastIndex;
		return isWrapped ? this.parseParenthesizedExpression(trimmedFactor) : this.parseCondition(trimmedFactor);
	}

	/**
	 * @description Parses a sub-expression wrapped in parentheses, ex: {@code (A = 1 OR B = 2)}, by parsing its body
	 * @param wrappedExpression The sub-expression, including its outer parentheses
	 * @return A {@link Soql.Criteria} tree
	 */
	private Soql.Criteria parseParenthesizedExpression(String wrappedExpression) {
		String body = wrappedExpression?.substring(1, wrappedExpression?.length() - 1)?.trim();
		return this.parseExpression(body);
	}

	/**
	 * @description Sets the FOR clause on the builder based on the clause value
	 * @param builder The {@link Soql.Builder} to modify
	 * @param forClause The FOR clause value (e.g. UPDATE, VIEW, REFERENCE)
	 */
	private void parseFor(Soql.Builder builder, String forClause) {
		String upperCaseClause = forClause?.toUpperCase();
		if (upperCaseClause?.startsWith('UPDATE') == true) {
			builder?.setUsage(Soql.Usage.FOR_UPDATE);
		} else if (upperCaseClause?.startsWith('VIEW') == true) {
			builder?.setUsage(Soql.Usage.FOR_VIEW);
		} else if (upperCaseClause?.startsWith('REFERENCE') == true) {
			builder?.setUsage(Soql.Usage.FOR_REFERENCE);
		}
	}

	/**
	 * @description Sets the FROM clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param fromClause The entity name
	 */
	private void parseFrom(Soql.Builder builder, String fromClause) {
		builder?.setFrom(fromClause);
	}

	/**
	 * @description Parses the GROUP BY clause and adds each field to the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param groupByClause The GROUP BY clause content; an empty clause has no fields to add
	 */
	private void parseGroupBy(Soql.Builder builder, String groupByClause) {
		List<String> fieldNames = this.splitOnTopLevelDelimiter(groupByClause, ',');
		for (String fieldName : fieldNames) {
			String trimmedFieldName = fieldName?.trim();
			builder?.addGroupBy(trimmedFieldName);
		}
	}

	/**
	 * @description Parses the HAVING clause into a criteria tree and sets it on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param havingClause The HAVING clause content
	 */
	private void parseHaving(Soql.Builder builder, String havingClause) {
		if (String.isNotBlank(havingClause)) {
			Soql.ConditionalLogic logic = this.parseCriteriaLogic(havingClause);
			builder?.setHavingCriteria(logic);
		}
	}

	/**
	 * @description Sets the LIMIT clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param limitClause The LIMIT value
	 */
	private void parseLimit(Soql.Builder builder, String limitClause) {
		if (String.isNotBlank(limitClause)) {
			Integer rowLimit = Integer.valueOf(limitClause);
			builder?.setRowLimit(rowLimit);
		}
	}

	/**
	 * @description Sets the OFFSET clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param offsetClause The OFFSET value
	 */
	private void parseOffset(Soql.Builder builder, String offsetClause) {
		if (String.isNotBlank(offsetClause)) {
			Integer offset = Integer.valueOf(offsetClause);
			builder?.setRowOffset(offset);
		}
	}

	/**
	 * @description Parses the ORDER BY clause and adds each item verbatim to the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param orderByClause The ORDER BY clause content; an empty clause has no items to add
	 */
	private void parseOrderBy(Soql.Builder builder, String orderByClause) {
		List<String> orderByItems = this.splitOnTopLevelDelimiter(orderByClause, ',');
		for (String orderByItem : orderByItems) {
			String trimmedItem = orderByItem?.trim();
			builder?.addRawOrderBy(trimmedItem);
		}
	}

	/**
	 * @description Parses the SELECT clause and registers each item (field, aggregation, or subquery) on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param selectClause The SELECT clause content (after the SELECT keyword)
	 */
	private void parseSelect(Soql.Builder builder, String selectClause) {
		builder?.deselectAll();
		List<String> selectItems = this.splitOnTopLevelDelimiter(selectClause, ',');
		for (String selectItem : selectItems) {
			this.parseSelectItem(builder, selectItem);
		}
	}

	/**
	 * @description Registers one SELECT item on the builder as a subquery, an aggregation, or a field
	 * @param builder The {@link Soql.Builder} to modify
	 * @param selectItem The item as written, ex: {@code COUNT(Id) total}
	 */
	private void parseSelectItem(Soql.Builder builder, String selectItem) {
		String trimmedItem = selectItem?.trim();
		if (trimmedItem?.startsWith('(') == true) {
			this.parseSubquery(builder, trimmedItem);
		} else if (this.isAggregation(trimmedItem)) {
			this.parseAggregation(builder, trimmedItem);
		} else {
			builder?.addSelect(trimmedItem);
		}
	}

	/**
	 * @description Registers a parenthesized subquery as a SELECT item; one with no FROM clause is ignored
	 * @param builder The {@link Soql.Builder} to add the subquery to
	 * @param subquery The parenthesized subquery, e.g. {@code (SELECT Id FROM Contacts)}
	 */
	private void parseSubquery(Soql.Builder builder, String subquery) {
		String body = subquery?.substring(1, subquery?.length() - 1)?.trim();
		Integer fromPosition = body?.toUpperCase()?.indexOf(' FROM ');
		if (fromPosition >= 0) {
			Soql.InnerQuery innerQuery = this.buildInnerQuery(body, fromPosition);
			builder?.addSelect(innerQuery);
		}
	}

	/**
	 * @description Parses a subquery body into an inner query on the relationship it selects from
	 * @param body The subquery, without its parentheses, ex: {@code SELECT Id FROM Contacts}
	 * @param fromPosition The index of the space before the body's FROM keyword
	 * @return The parsed {@link Soql.InnerQuery}
	 */
	private Soql.InnerQuery buildInnerQuery(String body, Integer fromPosition) {
		String selectPart = body?.substring(0, fromPosition)?.trim();
		String fromPart = body?.substring(fromPosition + 6)?.trim();
		Boolean hasSelectKeyword = selectPart?.toUpperCase()?.startsWith('SELECT ') == true;
		String selectClause = hasSelectKeyword ? selectPart?.substring(7)?.trim() : selectPart;
		String objectName = fromPart?.split(' ')?.get(0);
		Soql.InnerQuery innerQuery = new Soql.InnerQuery(objectName);
		String innerQueryString = 'SELECT ' + selectClause + ' FROM ' + fromPart;
		this.parse(innerQuery, innerQueryString);
		return innerQuery;
	}

	/**
	 * @description Sets the USING SCOPE clause on the builder when the scope name is recognized
	 * @param builder The {@link Soql.Builder} to modify
	 * @param usingScopeClause The scope name
	 */
	private void parseUsingScope(Soql.Builder builder, String usingScopeClause) {
		if (String.isNotBlank(usingScopeClause)) {
			Soql.Scope scope = this.getScopeByName(usingScopeClause);
			builder?.setScope(scope);
		}
	}

	/**
	 * @description Parses a raw SOQL value token into an Apex type, ex: Boolean, Date, Integer, or List
	 * A bind or string literal stays as written
	 * @param token The raw value token from the query
	 * @return The parsed value, or the token as written if no conversion applies
	 */
	@TestVisible
	private Object parseValue(String token) {
		return VALUE_PARSER?.parse(token);
	}

	/**
	 * @description Parses the WHERE clause into a criteria tree and sets it on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param whereClause The WHERE clause content
	 */
	private void parseWhere(Soql.Builder builder, String whereClause) {
		if (String.isNotBlank(whereClause)) {
			Soql.ConditionalLogic logic = this.parseCriteriaLogic(whereClause);
			builder?.setWhereCriteria(logic);
		}
	}

	/**
	 * @description Sets the WITH clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param withClause The WITH clause value
	 */
	private void parseWith(Soql.Builder builder, String withClause) {
		builder?.setWithClause(withClause);
	}

	/**
	 * @description Splits {@code text} on each {@code delimiter} outside parentheses and string literals
	 * @param text The string to split
	 * @param delimiter The delimiter to split on, in upper case
	 * @return The substrings between top-level delimiters, without an empty last one
	 */
	private List<String> splitOnTopLevelDelimiter(String text, String delimiter) {
		SoqlParser.TopLevelSplitter splitter = new SoqlParser.TopLevelSplitter(text, delimiter);
		return splitter?.split();
	}

	/** @description Finds top-level SOQL operators, ex: {@code !=} or {@code NOT IN}, in a condition expression */
	private class OperatorLexer {
		/**
		 * @description Finds the first {@code operator} in {@code expression} outside parentheses and string literals
		 * @param expression The expression to search
		 * @param operator The operator symbol to find
		 * @return The index of the operator, or -1 if not found
		 */
		private Integer findPosition(String expression, String operator) {
			SoqlParser.TopLevelTracker tracker = new SoqlParser.TopLevelTracker();
			Integer position = -1;
			for (Integer index = 0; position < 0 && index <= expression?.length() - operator?.length(); index++) {
				Boolean isTopLevel = tracker?.trackCharacter(expression, index);
				position = isTopLevel && this.isOperatorAt(expression, index, operator) ? index : -1;
			}
			return position;
		}

		/**
		 * @description Returns true if {@code operator} appears at {@code index} in {@code expression}
		 * A word operator must sit at a word boundary, so `IN` isn't read in `Industry`; a symbol may touch operands
		 * @param expression The expression to inspect
		 * @param index The position to test
		 * @param operator The operator symbol to match
		 * @return True if the operator matches at this position
		 */
		private Boolean isOperatorAt(String expression, Integer index, String operator) {
			Boolean isSeparated =
				operator?.isAlphaSpace() == false || this.isAtWordBoundary(expression, index, operator);
			return isSeparated && expression?.substring(index, index + operator?.length())?.toUpperCase() == operator;
		}

		/**
		 * @description Returns true if whitespace or the string's ends surround the operator at {@code index}
		 * An opening parenthesis may also follow it, ex: {@code IN(}
		 * @param expression The expression to inspect
		 * @param index The start index of the potential operator match
		 * @param operator The operator symbol being tested
		 * @return True if the match is at a word boundary
		 */
		private Boolean isAtWordBoundary(String expression, Integer index, String operator) {
			Integer afterIndex = index + operator?.length();
			Boolean isBoundaryAfter =
				SoqlParser.isTokenBoundary(expression, afterIndex) ||
				expression?.charAt(afterIndex) == OPEN_PARENTHESIS;
			return SoqlParser.isTokenBoundary(expression, index - 1) && isBoundaryAfter;
		}
	}

	/** @description Holds a query and its keyword positions, so parse methods share them without long parameters */
	private class ParseContext {
		/** @description The raw query string being parsed */
		private final String queryString;
		/** @description Each keyword found in the query, mapped to its starting character position */
		private final Map<String, Integer> positionsByKeyword;

		/**
		 * @description Constructs a SoqlParser.ParseContext with the given query and positions
		 * @param queryString The raw SOQL query string
		 * @param positionsByKeyword The keyword positions produced by {@link SoqlParser.Scanner#scan}
		 */
		private ParseContext(String queryString, Map<String, Integer> positionsByKeyword) {
			this.queryString = queryString;
			this.positionsByKeyword = positionsByKeyword;
		}
	}

	/** @description Finds the single quotes that open or close SOQL string literals, skipping escaped ones */
	private class QuoteDetector {
		/**
		 * @description Returns true if the character at {@code index} in {@code text} is an unescaped single quote
		 * @param text The string to inspect
		 * @param index The character index to test
		 * @return True if the character is {@code '} and follows an even number of backslashes
		 */
		private Boolean isUnescapedQuote(String text, Integer index) {
			Boolean isQuote = text?.charAt(index) == SINGLE_QUOTE;
			return isQuote && this.hasEvenBackslashesBefore(text, index);
		}

		/**
		 * @description Returns true if an even number of backslashes, including none, precede {@code index}
		 * @param text The string to inspect
		 * @param index The character index to count back from
		 * @return True if the backslashes before {@code index} all escape each other
		 */
		private Boolean hasEvenBackslashesBefore(String text, Integer index) {
			Integer runStart = index;
			while (runStart > 0 && text?.charAt(runStart - 1) == BACKSLASH) {
				runStart--;
			}
			return Math.mod(index - runStart, 2) == 0;
		}
	}

	/** @description Walks a SOQL query one character at a time and records where each top-level keyword starts */
	private class Scanner {
		/** @description Each recognized SOQL keyword, mapped to its starting character index in the query */
		private final Map<String, Integer> positionsByKeyword;
		/** @description The raw query string being scanned; keywords match it case-insensitively */
		private final String rawQuery;
		/** @description Tracks whether each character sits inside a string literal or parentheses */
		private final SoqlParser.TopLevelTracker tracker;

		/**
		 * @description Constructs a SoqlParser.Scanner for the given query string
		 * @param queryString The SOQL query string to scan
		 */
		private Scanner(String queryString) {
			this.positionsByKeyword = new Map<String, Integer>{};
			this.rawQuery = queryString;
			this.tracker = new SoqlParser.TopLevelTracker();
		}

		/**
		 * @description Walks the query and returns a map of keyword to character position; SELECT is always at 0
		 * Other keywords count only at top level, at the start of the query or just after whitespace
		 * @return The keyword positions
		 */
		private Map<String, Integer> scan() {
			for (Integer index = 0; index < this.rawQuery?.length(); index++) {
				this.scanCharacter(index);
			}
			this.positionsByKeyword?.put(SELECT_KEYWORD, 0);
			return this.positionsByKeyword;
		}

		/**
		 * @description Tracks the character at {@code index}, then records any keyword that starts there
		 * @param index The character index to visit
		 */
		private void scanCharacter(Integer index) {
			Boolean isTopLevel = this.tracker?.trackCharacter(this.rawQuery, index);
			if (isTopLevel && SoqlParser.isTokenBoundary(this.rawQuery, index - 1)) {
				this.tryRecordAllKeywords(index);
			}
		}

		/**
		 * @description Attempts to match and record every keyword at {@code index}
		 * Recording SELECT here is harmless: scan() pins it at 0 afterward
		 * @param index The character index to test, already known to follow a word boundary
		 */
		private void tryRecordAllKeywords(Integer index) {
			for (String keyword : ALL_KEYWORDS) {
				this.tryRecordKeyword(keyword, index);
			}
		}

		/**
		 * @description Records {@code keyword} at {@code index} if it isn't recorded yet and matches there
		 * The match ignores case and must end at a word boundary
		 * @param keyword The keyword to attempt to match
		 * @param index The character index to test, already known to follow a word boundary
		 */
		private void tryRecordKeyword(String keyword, Integer index) {
			Integer endIndex = index + keyword?.length();
			// The cheap checks run before the substring
			Boolean isCandidate =
				this.positionsByKeyword?.containsKey(keyword) == false &&
				endIndex <= this.rawQuery?.length() &&
				SoqlParser.isTokenBoundary(this.rawQuery, endIndex);
			// Matching the raw query, not an upper-cased copy, keeps indexes aligned: `ß` upper-cases to `SS`
			if (isCandidate && this.rawQuery?.substring(index, endIndex)?.equalsIgnoreCase(keyword) == true) {
				this.positionsByKeyword?.put(keyword, index);
			}
		}
	}

	/**
	 * @description Tracks string-literal and parenthesis state while a caller walks a SOQL string
	 * The caller uses it to tell whether a character sits at the top level
	 */
	private class TopLevelTracker {
		/** @description Whether the walk is currently inside a string literal */
		private Boolean inString;
		/** @description The current parenthesis nesting depth */
		private Integer parenthesisDepth;

		/** @description Starts outside any string literal or parentheses */
		private TopLevelTracker() {
			this.inString = false;
			this.parenthesisDepth = 0;
		}

		/**
		 * @description Updates the state for the character at {@code index}: an unescaped quote toggles string mode
		 * A parenthesis outside a string changes the depth
		 * @param text The string being walked
		 * @param index The character index to visit
		 * @return True if the character is not a quote and sits outside string literals and parentheses
		 */
		private Boolean trackCharacter(String text, Integer index) {
			Boolean isQuote = QUOTE_DETECTOR?.isUnescapedQuote(text, index);
			if (isQuote) {
				this.inString = (this.inString == false);
			} else if (this.inString == false) {
				Integer character = text?.charAt(index);
				this.parenthesisDepth += DEPTH_CHANGES_BY_CHARACTER?.get(character) ?? 0;
			}
			return isQuote == false && this.inString == false && this.parenthesisDepth == 0;
		}
	}

	/** @description Splits a string on each delimiter that sits outside parentheses and string literals */
	private class TopLevelSplitter {
		/** @description The string being split */
		private final String text;
		/** @description The delimiter to split on, in upper case, ex: {@code ' AND '} */
		private final String delimiter;
		/** @description The parts found so far, in order */
		private final List<String> parts;
		/** @description Tracks whether each character sits inside a string literal or parentheses */
		private final SoqlParser.TopLevelTracker tracker;
		/** @description Where the current part starts, just after the last delimiter found */
		private Integer partStart;

		/**
		 * @description Starts the walk at the beginning of the text, at the top level
		 * @param text The string to split
		 * @param delimiter The delimiter to split on, in upper case
		 */
		private TopLevelSplitter(String text, String delimiter) {
			this.text = text;
			this.delimiter = delimiter;
			this.parts = new List<String>{};
			this.tracker = new SoqlParser.TopLevelTracker();
			this.partStart = 0;
		}

		/**
		 * @description Walks the text and returns the parts between top-level delimiters
		 * @return The parts, in order, without an empty last one
		 */
		private List<String> split() {
			for (Integer index = 0; index <= this.text?.length() - this.delimiter?.length(); index++) {
				this.splitAt(index);
			}
			this.addTrailingPart();
			return this.parts;
		}

		/**
		 * @description Ends the current part at {@code index} if a top-level delimiter starts there
		 * A match can't start inside the delimiter just found, ex: the second ` AND ` in ` AND AND `
		 * @param index The character index to visit
		 */
		private void splitAt(Integer index) {
			Boolean isTopLevel = this.tracker?.trackCharacter(this.text, index);
			if (isTopLevel && index >= this.partStart && this.isDelimiterAt(index)) {
				this.addPart(index);
			}
		}

		/**
		 * @description Returns true if the delimiter appears at {@code index}, ignoring case
		 * @param index The position to test
		 * @return True if the delimiter matches at this position
		 */
		private Boolean isDelimiterAt(Integer index) {
			return this.text?.substring(index, index + this.delimiter?.length())?.toUpperCase() == this.delimiter;
		}

		/**
		 * @description Adds the part that ends at {@code delimiterIndex}, then starts the next part after the delimiter
		 * @param delimiterIndex The index where the delimiter starts
		 */
		private void addPart(Integer delimiterIndex) {
			String part = this.text?.substring(this.partStart, delimiterIndex);
			this.parts?.add(part);
			this.partStart = delimiterIndex + this.delimiter?.length();
		}

		/** @description Adds the text after the last delimiter, or the whole text if none, unless it's empty */
		private void addTrailingPart() {
			if (this.partStart < this.text?.length()) {
				String trailingPart = this.text?.substring(this.partStart);
				this.parts?.add(trailingPart);
			}
		}
	}

	/**
	 * @description A value that must render as the query wrote it, ex: `TODAY`, a subquery, a bind, or a string literal
	 * {@link Soql.Condition} would otherwise quote a String, unquote one that looks like a date literal, or read a bind
	 */
	private class VerbatimValue {
		/** @description The token, as written */
		private final String token;

		/**
		 * @description Wraps the token
		 * @param token The token, as written
		 */
		private VerbatimValue(String token) {
			this.token = token;
		}

		/**
		 * @description Renders the token as written
		 * @return The token
		 */
		public override String toString() {
			return this.token;
		}
	}

	/** @description Converts raw SOQL value tokens into their corresponding Apex types */
	private class ValueParser {
		/**
		 * @description Converts a raw SOQL token into its corresponding Apex type
		 * @param token The raw token string from the query
		 * @return The parsed Apex value
		 */
		private Object parse(String token) {
			String trimmedToken = token?.trim();
			String upperCaseToken = trimmedToken?.toUpperCase();
			if (upperCaseToken == 'NULL') {
				return null;
			} else if (upperCaseToken == 'TRUE') {
				return true;
			} else if (upperCaseToken == 'FALSE') {
				return false;
			} else if (trimmedToken?.startsWith(':') == true || trimmedToken?.startsWith('\'') == true) {
				return new SoqlParser.VerbatimValue(trimmedToken);
			} else if (trimmedToken?.startsWith('(') == true) {
				return this.parseList(trimmedToken);
			} else if (this.isDateTime(upperCaseToken)) {
				return this.parseDateTime(trimmedToken);
			} else if (this.isDate(upperCaseToken)) {
				return this.parseDate(trimmedToken);
			} else {
				return this.parseNumeric(trimmedToken);
			}
		}

		/**
		 * @description Returns true if {@code token} matches the YYYY-MM-DD date format
		 * @param token The uppercase token to test
		 * @return True if the token represents a date
		 */
		private Boolean isDate(String token) {
			return token?.length() == 10 && this.isValidDatePrefix(token);
		}

		/**
		 * @description Returns true if {@code token} matches the YYYY-MM-DDTHH:mm:ssZ datetime format
		 * @param token The uppercase token to test
		 * @return True if the token represents a datetime
		 */
		private Boolean isDateTime(String token) {
			// left() returns a shorter string whole, which then fails the prefix's length check
			String datePrefix = token?.left(10);
			return token?.contains('T') == true && this.isValidDatePrefix(datePrefix);
		}

		/**
		 * @description Validates that the first ten characters of a string form a plausible YYYY-MM-DD date
		 * @param datePrefix The ten-character substring to validate
		 * @return True if the prefix has valid separators and numeric month/day values
		 */
		private Boolean isValidDatePrefix(String datePrefix) {
			Boolean hasSeparators =
				datePrefix?.length() == 10 &&
				datePrefix?.substring(4, 5) == '-' &&
				datePrefix?.substring(7, 8) == '-';
			return hasSeparators && this.hasValidMonthDay(datePrefix);
		}

		/**
		 * @description Returns true if a YYYY-MM-DD prefix has a month from 1 to 12 and a day from 1 to 31
		 * @param datePrefix The ten-character prefix, with its separators already checked
		 * @return True if the month and day are numeric and in range
		 */
		private Boolean hasValidMonthDay(String datePrefix) {
			try {
				String monthText = datePrefix?.substring(5, 7);
				String dayText = datePrefix?.substring(8, 10);
				Integer month = Integer.valueOf(monthText);
				Integer day = Integer.valueOf(dayText);
				return month >= 1 && month <= 12 && day >= 1 && day <= 31;
			} catch (Exception error) {
				return false;
			}
		}

		/**
		 * @description Parses a date string into an Apex {@link Date}, keeping the token as written if parsing fails
		 * @param token The trimmed date token to parse
		 * @return A {@link Date}, or the token as written on failure
		 */
		private Object parseDate(String token) {
			try {
				return Date.valueOf(token);
			} catch (Exception error) {
				return new SoqlParser.VerbatimValue(token);
			}
		}

		/**
		 * @description Parses a datetime string into an Apex {@link DateTime}, keeping the token as written on failure
		 * @param token The trimmed datetime token to parse
		 * @return A {@link DateTime}, or the token as written on failure
		 */
		private Object parseDateTime(String token) {
			try {
				return DateTime.valueOfGmt(token);
			} catch (Exception error) {
				return new SoqlParser.VerbatimValue(token);
			}
		}

		/**
		 * @description Parses a parenthesized list token into a {@link List} of values
		 * A list body that contains a subquery stays as written
		 * @param token The trimmed list token, e.g. {@code ('a', 'b')}
		 * @return A {@link List<Object>} of values, or the token as written for subqueries
		 */
		private Object parseList(String token) {
			String body = this.unwrap(token);
			Boolean isSubquery = body?.toUpperCase()?.contains('SELECT') == true;
			if (isSubquery) {
				return new SoqlParser.VerbatimValue(token);
			} else {
				return this.parseListItems(body);
			}
		}

		/**
		 * @description Parses each item of a list body like any other value, ex: `1` as an Integer
		 * @param body The list body, without its parentheses
		 * @return The parsed items, in order
		 */
		private List<Object> parseListItems(String body) {
			SoqlParser.ListSplitter splitter = new SoqlParser.ListSplitter(body);
			List<Object> items = new List<Object>{};
			for (String item : splitter?.split()) {
				Object value = this.parse(item);
				items?.add(value);
			}
			return items;
		}

		/**
		 * @description Parses a numeric token as an Integer, then as a Decimal
		 * @param token The trimmed numeric token to parse
		 * @return An {@link Integer}, {@link Decimal}, or the token as written
		 */
		private Object parseNumeric(String token) {
			try {
				return Integer.valueOf(token);
			} catch (Exception error) {
				return this.parseDecimal(token);
			}
		}

		/**
		 * @description Parses a token that isn't an Integer as a Decimal
		 * Anything else, ex: a date literal, stays as written
		 * @param token The trimmed token to parse
		 * @return A {@link Decimal}, or the token as written
		 */
		private Object parseDecimal(String token) {
			try {
				return Decimal.valueOf(token);
			} catch (Exception error) {
				return new SoqlParser.VerbatimValue(token);
			}
		}

		/**
		 * @description Unwraps a LIKE string literal, so a simple pattern can map to an operator, ex: CONTAINS
		 * A raw pattern renders as written instead
		 * @param token The raw token string from the query
		 * @return The pattern with escaped single quotes resolved, or the parsed value if it isn't a string literal
		 */
		private Object parsePattern(String token) {
			String trimmedToken = token?.trim();
			Boolean isLiteral = trimmedToken?.startsWith('\'') == true;
			return isLiteral ? this.unwrap(trimmedToken)?.replace('\\\'', '\'') : this.parse(token);
		}

		/**
		 * @description Removes a token's enclosing characters, ex: a string literal's quotes or a list's parentheses
		 * @param token The trimmed, enclosed token
		 * @return The text between the enclosing characters
		 */
		private String unwrap(String token) {
			return token?.substring(1, token?.length() - 1);
		}
	}

	/**
	 * @description Splits a list body on the commas outside its string literals
	 * Unlike {@link SoqlParser.TopLevelSplitter}, parentheses don't group, and an empty last item stays
	 */
	private class ListSplitter {
		/** @description The list body, without its parentheses */
		private final String body;
		/** @description The items found so far, as written */
		private final List<String> items;
		/** @description Whether the walk is currently inside a string literal */
		private Boolean inString;
		/** @description Where the current item starts, just after the last comma found */
		private Integer itemStart;

		/**
		 * @description Starts the walk at the beginning of the body, outside any string literal
		 * @param body The list body, without its parentheses
		 */
		private ListSplitter(String body) {
			this.body = body;
			this.items = new List<String>{};
			this.inString = false;
			this.itemStart = 0;
		}

		/**
		 * @description Walks the body and returns its items
		 * @return The raw items, in order
		 */
		private List<String> split() {
			for (Integer index = 0; index < this.body?.length(); index++) {
				this.splitAt(index);
			}
			this.addLastItem();
			return this.items;
		}

		/**
		 * @description Toggles string mode at an unescaped quote, or ends the current item at a comma outside strings
		 * @param index The character index to visit
		 */
		private void splitAt(Integer index) {
			String character = this.body?.substring(index, index + 1);
			if (QUOTE_DETECTOR?.isUnescapedQuote(this.body, index)) {
				this.inString = (this.inString == false);
			} else if (this.inString == false && character == ',') {
				this.addItem(index);
			}
		}

		/**
		 * @description Adds the item that ends at {@code commaIndex}, then starts the next item after the comma
		 * @param commaIndex The index of the comma that ends the item
		 */
		private void addItem(Integer commaIndex) {
			String item = this.body?.substring(this.itemStart, commaIndex);
			this.items?.add(item);
			this.itemStart = commaIndex + 1;
		}

		/** @description Adds the text after the last comma, or the whole body if none, even when it's empty */
		private void addLastItem() {
			String lastItem = this.body?.substring(this.itemStart);
			this.items?.add(lastItem);
		}
	}

	/**
	 * @description Renders a LIKE or NOT LIKE pattern as written, ex: {@code '%foo%bar%'}
	 * Unlike {@link Soql.ContainsOperator}, it adds no wildcards around the value
	 */
	private class RawLikeOperator extends Soql.Operator {
		/**
		 * @description Wraps the LIKE token, since Soql.Operator's constructor is protected
		 * @param token The operator, ex: `LIKE` or `NOT LIKE`
		 */
		private RawLikeOperator(String token) {
			super(token);
		}
	}
}
