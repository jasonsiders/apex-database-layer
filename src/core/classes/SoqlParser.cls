/**
 * @description Parses a SOQL string onto a {@link Soql.Builder}, so callers can start from a query and keep building it
 */
@SuppressWarnings(
	'PMD.CognitiveComplexity,PMD.CyclomaticComplexity,PMD.ExcessiveClassLength,PMD.PropertyNamingConventions'
)
public class SoqlParser {
	// **** CONSTANTS **** //
	/** @description Shared OperatorLexer instance for resolving SOQL operator tokens */
	private static final SoqlParser.OperatorLexer OPERATORS = new SoqlParser.OperatorLexer();
	/** @description Shared QuoteDetector instance for finding string-literal boundaries */
	private static final SoqlParser.QuoteDetector QUOTES = new SoqlParser.QuoteDetector();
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
	/** @description Maximum integer value, used as a sentinel for keyword position comparisons */
	private static final Integer MAX_INT = 2147483647;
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
	private static final Integer OPEN_PAREN = '('.charAt(0);
	/** @description Character code of a closing parenthesis */
	private static final Integer CLOSE_PAREN = ')'.charAt(0);

	// **** PUBLIC **** //
	/**
	 * @description Parses a SOQL query string and applies the parsed clauses to the given builder
	 * @param builder The {@link Soql.Builder} to populate with parsed clauses
	 * @param str The SOQL query string to parse
	 * @throws System.QueryException If the query can't be parsed
	 */
	public void parse(Soql.Builder builder, String str) {
		try {
			Map<String, Integer> positions = new SoqlParser.Scanner(str)?.scan();
			SoqlParser.ParseContext context = new SoqlParser.ParseContext(str, positions);
			this.applyParsers(builder, context);
		} catch (Exception error) {
			String message = 'Invalid query: ' + str + '\n' + error + '\n' + error?.getStackTraceString();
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
		if (context?.positions?.containsKey(ALL_ROWS_KEYWORD) == true) {
			this.parseAllRows(builder);
		}
	}

	/**
	 * @description Builds an {@link Soql.Aggregation} from a function call token, ex: {@code COUNT(Id) cnt}
	 * @param token The raw aggregation token
	 * @return The constructed {@link Soql.Aggregation}
	 */
	private Soql.Aggregation buildAggregation(String token) {
		String upper = token.toUpperCase();
		Integer openParen = upper.indexOf('(');
		Integer closeParen = this.findMatchingParen(token, openParen);
		String functionName = upper.substring(0, openParen)?.trim();
		Soql.Function aggregateFunction = this.getFunctionByName(functionName);
		String field = token?.substring(openParen + 1, closeParen)?.trim();
		Soql.Aggregation aggregation = new Soql.Aggregation(aggregateFunction, field);
		String alias = token?.substring(closeParen + 1)?.trim();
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
		Integer startPos = context.positions?.get(keyword);
		if (startPos != null) {
			String nextKeyword = this.getNextKeyword(context.positions, keyword);
			Integer endPos = this.getClauseEndPos(context, nextKeyword);
			return context?.queryString?.substring(startPos + keyword?.length(), endPos)?.trim();
		} else {
			return '';
		}
	}

	/**
	 * @description Returns where a clause ends: the start of {@code nextKeyword}, or the end of the query if none
	 * @param context The {@link SoqlParser.ParseContext} containing query and positions
	 * @param nextKeyword The keyword immediately following the current clause, or null if none
	 * @return The character index at which the current clause ends
	 */
	private Integer getClauseEndPos(SoqlParser.ParseContext context, String nextKeyword) {
		return context?.positions?.get(nextKeyword) ?? context?.queryString?.length();
	}

	/**
	 * @description Finds the parenthesis that closes the one at {@code openIndex}, skipping nested pairs and literals
	 * @param str The string to search
	 * @param openIndex The index of the opening parenthesis
	 * @return The index of the matching closing parenthesis, or the string length if none found
	 */
	@TestVisible
	private Integer findMatchingParen(String str, Integer openIndex) {
		SoqlParser.TopLevelTracker tracker = new SoqlParser.TopLevelTracker();
		Integer closeIndex;
		for (Integer i = openIndex; closeIndex == null && i < str.length(); i++) {
			if (tracker.trackCharacter(str, i)) {
				closeIndex = i;
			}
		}
		return closeIndex ?? str.length();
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
	 * @description Returns the keyword that immediately follows {@code currentKeyword} in the query
	 * @param positions The keyword position map
	 * @param currentKeyword The keyword to find the successor of
	 * @return The next keyword name, or null if none follows
	 */
	private String getNextKeyword(Map<String, Integer> positions, String currentKeyword) {
		Integer currentPos = positions?.get(currentKeyword);
		String nextKeyword = null;
		Integer nextPos = MAX_INT;
		for (String keyword : ALL_KEYWORDS) {
			Integer pos = positions?.get(keyword);
			if (pos != null && pos > currentPos && pos < nextPos) {
				nextPos = pos;
				nextKeyword = keyword;
			}
		}
		return nextKeyword;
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
		String upper = token?.toUpperCase();
		Integer parenPos = upper?.indexOf('(');
		if (parenPos > 0) {
			String functionName = upper?.substring(0, parenPos)?.trim();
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
	 * @description Returns true if {@code index} falls outside {@code str} or on whitespace, ex: a space or newline,
	 * so a keyword or operator token next to it stands alone rather than being part of a longer word
	 * @param str The string to inspect
	 * @param index The character index just before or just after a candidate token
	 * @return True if the index is a token boundary
	 */
	private static Boolean isTokenBoundary(String str, Integer index) {
		return index < 0 || index >= str.length() || str.substring(index, index + 1).isWhitespace();
	}

	/**
	 * @description Combines parsed criteria under one logic type; a single criteria needs no wrapper
	 * @param parts The parsed criteria, in query order
	 * @param type The logic type joining them, ex: ALL_CONDITIONS for AND
	 * @return The single criteria, or a {@link Soql.ConditionalLogic} holding all of them
	 */
	private Soql.Criteria joinCriteria(List<Soql.Criteria> parts, Soql.LogicType type) {
		return parts?.size() == 1 ? parts?.get(0) : new Soql.ConditionalLogic().setLogicType(type).addCondition(parts);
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
	 * @description Splits {@code str} on top-level AND tokens and returns a parsed {@link Soql.Criteria} tree
	 * @param str The AND expression to parse
	 * @return A single {@link Soql.Condition} or a {@link Soql.ConditionalLogic} with ALL_CONDITIONS
	 */
	private Soql.Criteria parseAndExpr(String str) {
		List<Soql.Criteria> factors = this.parseFactors(str);
		return this.joinCriteria(factors, Soql.LogicType.ALL_CONDITIONS);
	}

	/**
	 * @description Parses a single WHERE/HAVING condition of the form {@code field operator value}
	 * @param str The condition string to parse
	 * @return A {@link Soql.Condition}, or one comparing the whole string to null if it has no operator
	 */
	@TestVisible
	private Soql.Condition parseCondition(String str) {
		Soql.Condition condition;
		for (Integer i = 0; condition == null && i < OPERATOR_PRECEDENCE.size(); i++) {
			condition = this.parseConditionWithOperator(str, OPERATOR_PRECEDENCE?.get(i));
		}
		return condition ?? new Soql.Condition(str, Soql.EQUALS, null);
	}

	/**
	 * @description Splits a condition at the first top-level {@code operatorSymbol}, then builds it
	 * @param str The condition string to parse
	 * @param operatorSymbol The operator to split on, ex: {@code !=}
	 * @return The parsed {@link Soql.Condition}, or null if the operator isn't in the condition
	 */
	private Soql.Condition parseConditionWithOperator(String str, String operatorSymbol) {
		Integer operatorPos = OPERATORS?.findPosition(str, operatorSymbol);
		if (operatorPos >= 0) {
			String fieldName = str?.substring(0, operatorPos)?.trim();
			String rawValue = str?.substring(operatorPos + operatorSymbol.length())?.trim();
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
			Soql.Operator operator = OPERATORS_BY_SYMBOL.get(operatorSymbol);
			Object value = this.parseValue(rawValue);
			return new Soql.Condition(fieldName, operator, value);
		}
	}

	/**
	 * @description Parses a LIKE or NOT LIKE condition; a simple wildcard pattern maps to a semantic operator, ex:
	 * {@link Soql.CONTAINS}, and any other pattern falls back to {@link SoqlParser.RawLikeOperator}
	 * @param fieldName The field name being compared
	 * @param operatorSymbol The operator symbol ('LIKE' or 'NOT LIKE')
	 * @param rawValue The raw value token from the query string
	 * @return A {@link Soql.Condition} with the appropriate operator and stripped value
	 */
	private Soql.Condition parseLikeCondition(String fieldName, String operatorSymbol, String rawValue) {
		Object parsed = VALUE_PARSER?.parsePattern(rawValue);
		String pattern = (parsed instanceof String) ? (String) parsed : null;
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
		Boolean leadingWild = isSimple && pattern?.startsWith('%') == true;
		Boolean trailingWild = isSimple && pattern?.endsWith('%') == true;
		Boolean negated = operatorSymbol == 'NOT LIKE';
		if (leadingWild && trailingWild) {
			return negated ? Soql.NOT_CONTAINS : Soql.CONTAINS;
		} else if (trailingWild) {
			return negated ? Soql.NOT_STARTS_WITH : Soql.STARTS_WITH;
		} else if (leadingWild) {
			return negated ? Soql.NOT_ENDS_WITH : Soql.ENDS_WITH;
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
	 * @description Parses a raw WHERE/HAVING expression into an AND group, so a condition added later narrows the
	 * results; a top-level OR becomes the group's single child rather than the group itself
	 * @param str The expression string to wrap
	 * @return A {@link Soql.ConditionalLogic} with ALL_CONDITIONS containing the parsed criteria
	 */
	private Soql.ConditionalLogic parseCriteriaLogic(String str) {
		Boolean hasTopLevelOr = this.splitTopLevelKeyword(str, ' OR ').size() > 1;
		List<Soql.Criteria> children = hasTopLevelOr ? this.parseOrGroup(str) : this.parseFactors(str);
		return new Soql.ConditionalLogic().addCondition(children);
	}

	/**
	 * @description Recursively parses a WHERE/HAVING expression, handling OR at the top level
	 * @param str The expression string to parse
	 * @return A {@link Soql.Criteria} tree
	 */
	private Soql.Criteria parseExpr(String str) {
		List<Soql.Criteria> andExprs = new List<Soql.Criteria>{};
		for (String part : this.splitTopLevelKeyword(str, ' OR ')) {
			Soql.Criteria andExpr = this.parseAndExpr(part);
			andExprs?.add(andExpr);
		}
		return this.joinCriteria(andExprs, Soql.LogicType.ANY_CONDITIONS);
	}

	/**
	 * @description Splits {@code str} on top-level AND tokens and parses each factor
	 * @param str The AND expression to parse
	 * @return The parsed factors, in query order
	 */
	private List<Soql.Criteria> parseFactors(String str) {
		List<Soql.Criteria> factors = new List<Soql.Criteria>{};
		for (String part : this.splitTopLevelKeyword(str, ' AND ')) {
			Soql.Criteria factor = this.parseFactor(part);
			factors?.add(factor);
		}
		return factors;
	}

	/**
	 * @description Parses an expression with a top-level OR into a list holding just its OR group
	 * @param str The OR expression to parse
	 * @return A single-item list holding the {@link Soql.ConditionalLogic} with ANY_CONDITIONS
	 */
	private List<Soql.Criteria> parseOrGroup(String str) {
		Soql.Criteria orGroup = this.parseExpr(str);
		return new List<Soql.Criteria>{ orGroup };
	}

	/**
	 * @description Parses a single term: either a parenthesized sub-expression or a leaf condition
	 * @param str The term string to parse
	 * @return A {@link Soql.Criteria}
	 */
	private Soql.Criteria parseFactor(String str) {
		String trimmed = str?.trim();
		Integer lastIndex = (trimmed?.length() ?? 0) - 1;
		Integer closeParen = this.findMatchingParen(trimmed, 0);
		Boolean isWrapped = trimmed?.startsWith('(') == true && closeParen == lastIndex;
		return isWrapped ? this.parseParenthesizedExpr(trimmed) : this.parseCondition(trimmed);
	}

	/**
	 * @description Parses a sub-expression wrapped in parentheses, ex: {@code (A = 1 OR B = 2)}, by parsing its body
	 * @param wrapped The sub-expression, including its outer parentheses
	 * @return A {@link Soql.Criteria} tree
	 */
	private Soql.Criteria parseParenthesizedExpr(String wrapped) {
		String body = wrapped?.substring(1, wrapped?.length() - 1)?.trim();
		return this.parseExpr(body);
	}

	/**
	 * @description Sets the FOR clause on the builder based on the clause value
	 * @param builder The {@link Soql.Builder} to modify
	 * @param forStr The FOR clause value (e.g. UPDATE, VIEW, REFERENCE)
	 */
	private void parseFor(Soql.Builder builder, String forStr) {
		String upper = forStr?.toUpperCase();
		if (upper?.startsWith('UPDATE') == true) {
			builder?.setUsage(Soql.Usage.FOR_UPDATE);
		} else if (upper?.startsWith('VIEW') == true) {
			builder?.setUsage(Soql.Usage.FOR_VIEW);
		} else if (upper?.startsWith('REFERENCE') == true) {
			builder?.setUsage(Soql.Usage.FOR_REFERENCE);
		}
	}

	/**
	 * @description Sets the FROM clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param fromStr The entity name string
	 */
	private void parseFrom(Soql.Builder builder, String fromStr) {
		builder?.setFrom(fromStr);
	}

	/**
	 * @description Parses the GROUP BY clause and adds each field to the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param groupByStr The GROUP BY clause content
	 */
	private void parseGroupBy(Soql.Builder builder, String groupByStr) {
		if (String.isNotBlank(groupByStr)) {
			for (String item : this.splitTopLevelKeyword(groupByStr, ',')) {
				String trimmed = item.trim();
				builder?.addGroupBy(trimmed);
			}
		}
	}

	/**
	 * @description Parses the HAVING clause into a criteria tree and sets it on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param havingStr The HAVING clause content
	 */
	private void parseHaving(Soql.Builder builder, String havingStr) {
		if (String.isNotBlank(havingStr)) {
			Soql.ConditionalLogic logic = this.parseCriteriaLogic(havingStr);
			builder?.setHavingCriteria(logic);
		}
	}

	/**
	 * @description Sets the LIMIT clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param limitStr The LIMIT value string
	 */
	private void parseLimit(Soql.Builder builder, String limitStr) {
		if (String.isNotBlank(limitStr)) {
			Integer rowLimit = Integer.valueOf(limitStr);
			builder?.setRowLimit(rowLimit);
		}
	}

	/**
	 * @description Sets the OFFSET clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param offsetStr The OFFSET value string
	 */
	private void parseOffset(Soql.Builder builder, String offsetStr) {
		if (String.isNotBlank(offsetStr)) {
			Integer offset = Integer.valueOf(offsetStr);
			builder?.setRowOffset(offset);
		}
	}

	/**
	 * @description Parses the ORDER BY clause and adds each item verbatim to the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param orderByStr The ORDER BY clause content
	 */
	private void parseOrderBy(Soql.Builder builder, String orderByStr) {
		if (String.isNotBlank(orderByStr)) {
			for (String item : this.splitTopLevelKeyword(orderByStr, ',')) {
				String trimmed = item?.trim();
				builder?.addRawOrderBy(trimmed);
			}
		}
	}

	/**
	 * @description Parses the SELECT clause and registers each item (field, aggregation, or subquery) on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param selectStr The SELECT clause content (after the SELECT keyword)
	 */
	private void parseSelect(Soql.Builder builder, String selectStr) {
		builder?.deselectAll();
		List<String> tokens = this.splitTopLevelKeyword(selectStr, ',');
		for (String item : tokens) {
			String token = item.trim();
			if (token?.startsWith('(') == true) {
				this.parseSubquery(builder, token);
			} else if (this.isAggregation(token)) {
				this.parseAggregation(builder, token);
			} else {
				builder?.addSelect(token);
			}
		}
	}

	/**
	 * @description Registers a parenthesized subquery token as a SELECT item; one with no FROM clause is ignored
	 * @param builder The {@link Soql.Builder} to add the subquery to
	 * @param subqueryStr The parenthesized subquery string, e.g. {@code (SELECT Id FROM Contacts)}
	 */
	private void parseSubquery(Soql.Builder builder, String subqueryStr) {
		String body = subqueryStr?.substring(1, subqueryStr?.length() - 1)?.trim();
		Integer fromPos = body?.toUpperCase()?.indexOf(' FROM ');
		if (fromPos >= 0) {
			Soql.InnerQuery innerQuery = this.buildInnerQuery(body, fromPos);
			builder?.addSelect(innerQuery);
		}
	}

	/**
	 * @description Parses a subquery body into an inner query on the relationship it selects from
	 * @param body The subquery, without its parentheses, ex: {@code SELECT Id FROM Contacts}
	 * @param fromPos The index of the space before the body's FROM keyword
	 * @return The parsed {@link Soql.InnerQuery}
	 */
	private Soql.InnerQuery buildInnerQuery(String body, Integer fromPos) {
		String selectPart = body?.substring(0, fromPos)?.trim();
		String fromPart = body?.substring(fromPos + 6)?.trim();
		Boolean hasSelectKeyword = selectPart?.toUpperCase()?.startsWith('SELECT ') == true;
		String fields = hasSelectKeyword ? selectPart?.substring(7)?.trim() : selectPart;
		String objectName = fromPart?.split(' ')?.get(0);
		Soql.InnerQuery innerQuery = new Soql.InnerQuery(objectName);
		this.parse(innerQuery, 'SELECT ' + fields + ' FROM ' + fromPart);
		return innerQuery;
	}

	/**
	 * @description Sets the USING SCOPE clause on the builder when the scope name is recognized
	 * @param builder The {@link Soql.Builder} to modify
	 * @param usingScopeStr The scope name string
	 */
	private void parseUsingScope(Soql.Builder builder, String usingScopeStr) {
		if (String.isNotBlank(usingScopeStr)) {
			Soql.Scope scope = this.getScopeByName(usingScopeStr);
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
	 * @param whereStr The WHERE clause content
	 */
	private void parseWhere(Soql.Builder builder, String whereStr) {
		if (String.isNotBlank(whereStr)) {
			Soql.ConditionalLogic logic = this.parseCriteriaLogic(whereStr);
			builder?.setWhereCriteria(logic);
		}
	}

	/**
	 * @description Sets the WITH clause on the builder
	 * @param builder The {@link Soql.Builder} to modify
	 * @param withStr The WITH clause value
	 */
	private void parseWith(Soql.Builder builder, String withStr) {
		builder?.setWithClause(withStr);
	}

	/**
	 * @description Splits {@code str} on each {@code delimiter} outside parentheses and string literals
	 * @param str The string to split
	 * @param delimiter The delimiter to split on
	 * @return A list of substrings between top-level delimiter occurrences
	 */
	private List<String> splitTopLevelKeyword(String str, String delimiter) {
		List<String> parts = new List<String>{};
		Integer lastPos = this.findParts(str, delimiter, parts);
		this.addTrailingPart(str, lastPos, parts);
		return parts;
	}

	/**
	 * @description Scans {@code str} one character at a time, adding each segment before a top-level delimiter
	 * @param str The string to scan
	 * @param delimiter The delimiter to split on
	 * @param parts The list to append segments to
	 * @return The position immediately after the last delimiter found, or 0 if none
	 */
	private Integer findParts(String str, String delimiter, List<String> parts) {
		SoqlParser.TopLevelTracker tracker = new SoqlParser.TopLevelTracker();
		Integer lastPos = 0;
		for (Integer i = 0; i <= str.length() - delimiter.length(); i++) {
			if (tracker.trackCharacter(str, i) && this.isDelimiterAt(str, i, delimiter)) {
				String part = str.substring(lastPos, i);
				parts?.add(part);
				lastPos = i + delimiter.length();
				// Skipping the delimiter's characters leaves the tracker correct: no delimiter has a quote or paren
				i = lastPos - 1;
			}
		}
		return lastPos;
	}

	/**
	 * @description Returns true if {@code delimiter} appears at position {@code i} in {@code str}
	 * @param str The string to inspect
	 * @param i The position to test
	 * @param delimiter The delimiter to match (case-insensitive)
	 * @return True if the delimiter matches at this position
	 */
	private Boolean isDelimiterAt(String str, Integer i, String delimiter) {
		return str?.substring(i, i + delimiter?.length())?.toUpperCase() == delimiter;
	}

	/**
	 * @description Adds the segment after the last delimiter to {@code parts}, or the whole string if none matched
	 * @param str The original string
	 * @param lastPos The position immediately after the last delimiter found
	 * @param parts The list to append the trailing segment to
	 */
	private void addTrailingPart(String str, Integer lastPos, List<String> parts) {
		if (lastPos < str?.length()) {
			String trailingPart = str?.substring(lastPos);
			parts?.add(trailingPart);
		} else if (parts?.isEmpty() == true) {
			parts?.add(str);
		}
	}

	/** @description Finds top-level SOQL operators, ex: {@code !=} or {@code NOT IN}, in a condition expression */
	private class OperatorLexer {
		/**
		 * @description Finds the first {@code operator} in {@code str} outside parentheses and string literals
		 * @param str The expression string to search
		 * @param operator The operator symbol to find
		 * @return The index of the operator, or -1 if not found
		 */
		private Integer findPosition(String str, String operator) {
			SoqlParser.TopLevelTracker tracker = new SoqlParser.TopLevelTracker();
			Integer position = -1;
			for (Integer i = 0; position < 0 && i <= str.length() - operator.length(); i++) {
				if (tracker.trackCharacter(str, i) && this.isOperatorAt(str, i, operator)) {
					position = i;
				}
			}
			return position;
		}

		/**
		 * @description Returns true if {@code operator} appears at position {@code i} in {@code str}
		 * A word operator must sit at a word boundary, so `IN` isn't read in `Industry`; a symbol may touch operands
		 * @param str The expression string
		 * @param i The position to test
		 * @param operator The operator symbol to match
		 * @return True if the operator matches at this position
		 */
		private Boolean isOperatorAt(String str, Integer i, String operator) {
			Boolean isSeparated = operator.isAlphaSpace() == false || this.isAtWordBoundary(str, i, operator);
			return isSeparated && str.substring(i, i + operator.length()).toUpperCase() == operator;
		}

		/**
		 * @description Returns true if whitespace or the string's ends surround the operator at position {@code i}
		 * An opening parenthesis may also follow it, ex: {@code IN(}
		 * @param str The expression string
		 * @param i The start index of the potential operator match
		 * @param operator The operator symbol being tested
		 * @return True if the match is at a word boundary
		 */
		private Boolean isAtWordBoundary(String str, Integer i, String operator) {
			Integer afterPos = i + operator.length();
			Boolean isAfterOk = SoqlParser.isTokenBoundary(str, afterPos) || str.charAt(afterPos) == OPEN_PAREN;
			return SoqlParser.isTokenBoundary(str, i - 1) && isAfterOk;
		}
	}

	/** @description Holds a query and its keyword positions, so parse methods share them without long parameters */
	private class ParseContext {
		/** @description The raw query string being parsed */
		private final String queryString;
		/** @description Map of keyword name to its starting character position in the query */
		private final Map<String, Integer> positions;

		/**
		 * @description Constructs a SoqlParser.ParseContext with the given query and positions
		 * @param queryString The raw SOQL query string
		 * @param positions The keyword position map produced by {@link SoqlParser.Scanner#scan}
		 */
		private ParseContext(String queryString, Map<String, Integer> positions) {
			this.queryString = queryString;
			this.positions = positions;
		}
	}

	/** @description Finds the single quotes that open or close SOQL string literals, skipping escaped ones */
	private class QuoteDetector {
		/**
		 * @description Returns true if the character at position {@code i} in {@code str} is an unescaped single quote
		 * @param str The string to inspect
		 * @param i The character index to test
		 * @return True if the character is {@code '} and follows an even number of backslashes
		 */
		private Boolean isUnescapedQuote(String str, Integer i) {
			Boolean isQuote = str.charAt(i) == SINGLE_QUOTE;
			return isQuote && this.hasEvenBackslashesBefore(str, i);
		}

		/**
		 * @description Returns true if an even number of backslashes, including none, precede position {@code i}
		 * @param str The string to inspect
		 * @param i The character index to count back from
		 * @return True if the backslashes before {@code i} all escape each other
		 */
		private Boolean hasEvenBackslashesBefore(String str, Integer i) {
			Integer start = i;
			while (start > 0 && str.charAt(start - 1) == BACKSLASH) {
				start--;
			}
			return Math.mod(i - start, 2) == 0;
		}
	}

	/** @description Walks a SOQL query one character at a time and records where each top-level keyword starts */
	private class Scanner {
		/** @description Map of recognized SOQL keyword to its starting character index in the query */
		private final Map<String, Integer> positions;
		/** @description The raw query string being scanned; keywords match it case-insensitively */
		private final String rawQuery;
		/** @description Tracks whether each character sits inside a string literal or parentheses */
		private final SoqlParser.TopLevelTracker tracker;

		/**
		 * @description Constructs a SoqlParser.Scanner for the given query string
		 * @param queryString The SOQL query string to scan
		 */
		private Scanner(String queryString) {
			this.positions = new Map<String, Integer>{};
			this.rawQuery = queryString;
			this.tracker = new SoqlParser.TopLevelTracker();
		}

		/**
		 * @description Walks the query and returns a map of keyword to character position; SELECT is always at 0
		 * Other keywords count only at top level, at the start of the query or just after whitespace
		 * @return The keyword position map
		 */
		private Map<String, Integer> scan() {
			for (Integer i = 0; i < this.rawQuery.length(); i++) {
				Boolean isTopLevel = this.tracker.trackCharacter(this.rawQuery, i);
				if (isTopLevel && SoqlParser.isTokenBoundary(this.rawQuery, i - 1)) {
					this.tryRecordAllKeywords(i);
				}
			}
			this.positions?.put(SELECT_KEYWORD, 0);
			return this.positions;
		}

		/**
		 * @description Attempts to match and record every non-SELECT keyword at position {@code i}
		 * @param i The character index to test, already known to follow a word boundary
		 */
		private void tryRecordAllKeywords(Integer i) {
			for (String keyword : ALL_KEYWORDS) {
				if (keyword != SELECT_KEYWORD) {
					this.tryRecordKeyword(keyword, i);
				}
			}
		}

		/**
		 * @description Records {@code keyword} at position {@code i} if it isn't recorded yet and matches there
		 * The match ignores case and must end at a word boundary
		 * @param keyword The keyword to attempt to match
		 * @param i The character index to test, already known to follow a word boundary
		 */
		private void tryRecordKeyword(String keyword, Integer i) {
			Integer endIndex = i + keyword.length();
			// The cheap checks run before the substring
			Boolean isCandidate =
				this.positions?.containsKey(keyword) == false &&
				endIndex <= this.rawQuery.length() &&
				SoqlParser.isTokenBoundary(this.rawQuery, endIndex);
			// Matching the raw query, not an upper-cased copy, keeps indexes aligned: `ß` upper-cases to `SS`
			if (isCandidate && this.rawQuery.substring(i, endIndex).equalsIgnoreCase(keyword)) {
				this.positions?.put(keyword, i);
			}
		}
	}

	/**
	 * @description Tracks string-literal and parenthesis state while a caller walks a SOQL string
	 * The caller uses it to tell whether a character sits at the top level
	 */
	private class TopLevelTracker {
		/** @description Whether the walk is currently inside a string literal */
		private Boolean inString = false;
		/** @description The current parenthesis nesting depth */
		private Integer parenDepth = 0;

		/**
		 * @description Updates the state for the character at {@code index}: an unescaped quote toggles string mode
		 * A parenthesis outside a string changes the depth
		 * @param str The string being walked
		 * @param index The character index to visit
		 * @return True if the character is not a quote and sits outside string literals and parentheses
		 */
		private Boolean trackCharacter(String str, Integer index) {
			Boolean isQuote = QUOTES?.isUnescapedQuote(str, index);
			if (isQuote) {
				this.inString = (this.inString == false);
			} else if (this.inString == false) {
				Integer character = str.charAt(index);
				this.parenDepth += character == OPEN_PAREN ? 1 : character == CLOSE_PAREN ? -1 : 0;
			}
			return isQuote == false && this.inString == false && this.parenDepth == 0;
		}
	}

	/**
	 * @description A value that must render exactly as the query wrote it, ex: `TODAY`, a subquery, a bind, or a
	 * string literal, since {@link Soql.Condition} may quote a String, unquote one that looks like a date literal, or
	 * read one as a bind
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
			String trimmed = token?.trim();
			String upper = trimmed?.toUpperCase();
			if (upper == 'NULL') {
				return null;
			} else if (upper == 'TRUE') {
				return true;
			} else if (upper == 'FALSE') {
				return false;
			} else if (trimmed?.startsWith(':') == true || trimmed?.startsWith('\'') == true) {
				return new SoqlParser.VerbatimValue(trimmed);
			} else if (trimmed?.startsWith('(') == true) {
				return this.parseList(trimmed);
			} else if (this.isDateTime(upper)) {
				return this.parseDateTime(trimmed);
			} else if (this.isDate(upper)) {
				return this.parseDate(trimmed);
			} else {
				return this.parseNumeric(trimmed);
			}
		}

		/**
		 * @description Returns true if {@code str} matches the YYYY-MM-DD date format
		 * @param str The uppercase string to test
		 * @return True if the string represents a date
		 */
		private Boolean isDate(String str) {
			return str?.length() == 10 && this.isValidDatePrefix(str);
		}

		/**
		 * @description Returns true if {@code str} matches the YYYY-MM-DDTHH:mm:ssZ datetime format
		 * @param str The uppercase string to test
		 * @return True if the string represents a datetime
		 */
		private Boolean isDateTime(String str) {
			// left() returns a shorter string whole, which then fails the prefix's length check
			String datePrefix = str?.left(10);
			return str?.contains('T') == true && this.isValidDatePrefix(datePrefix);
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
			return hasSeparators && this.hasValidMonthAndDay(datePrefix);
		}

		/**
		 * @description Returns true if a YYYY-MM-DD prefix has a month from 1 to 12 and a day from 1 to 31
		 * @param datePrefix The ten-character prefix, with its separators already checked
		 * @return True if the month and day are numeric and in range
		 */
		private Boolean hasValidMonthAndDay(String datePrefix) {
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
		 * @param trimmed The date string to parse
		 * @return A {@link Date}, or the token as written on failure
		 */
		private Object parseDate(String trimmed) {
			try {
				return Date.valueOf(trimmed);
			} catch (Exception error) {
				return new SoqlParser.VerbatimValue(trimmed);
			}
		}

		/**
		 * @description Parses a datetime string into an Apex {@link DateTime}, keeping the token as written on failure
		 * @param trimmed The datetime string to parse
		 * @return A {@link DateTime}, or the token as written on failure
		 */
		private Object parseDateTime(String trimmed) {
			try {
				return DateTime.valueOfGmt(trimmed);
			} catch (Exception error) {
				return new SoqlParser.VerbatimValue(trimmed);
			}
		}

		/**
		 * @description Parses a parenthesized list token into a {@link List} of values
		 * A list body that contains a subquery stays as written
		 * @param trimmed The parenthesized list string, e.g. {@code ('a', 'b')}
		 * @return A {@link List<Object>} of values, or the token as written for subqueries
		 */
		private Object parseList(String trimmed) {
			String body = this.unwrap(trimmed);
			Boolean isSubquery = body.toUpperCase().contains('SELECT');
			if (isSubquery) {
				return new SoqlParser.VerbatimValue(trimmed);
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
			List<Object> items = new List<Object>{};
			for (String item : this.splitList(body)) {
				Object value = this.parse(item);
				items?.add(value);
			}
			return items;
		}

		/**
		 * @description Splits a comma-delimited list body on top-level commas, respecting string literals
		 * @param str The list body string to split (without surrounding parentheses)
		 * @return A list of raw item strings
		 */
		private List<String> splitList(String str) {
			List<String> parts = new List<String>{};
			Boolean inString = false;
			Integer lastPos = 0;
			for (Integer i = 0; i < str.length(); i++) {
				String character = str.substring(i, i + 1);
				if (QUOTES?.isUnescapedQuote(str, i)) {
					inString = (inString == false);
				} else if (inString == false && character == ',') {
					String part = str.substring(lastPos, i);
					parts?.add(part);
					lastPos = i + 1;
				}
			}
			String lastPart = str.substring(lastPos);
			parts?.add(lastPart);
			return parts;
		}

		/**
		 * @description Parses a numeric string as an Integer, then as a Decimal
		 * Anything else, ex: a date literal, stays as written
		 * @param trimmed The numeric string to parse
		 * @return An {@link Integer}, {@link Decimal}, or the token as written
		 */
		private Object parseNumeric(String trimmed) {
			try {
				return Integer.valueOf(trimmed);
			} catch (Exception integerError) {
				try {
					return Decimal.valueOf(trimmed);
				} catch (Exception decimalError) {
					return new SoqlParser.VerbatimValue(trimmed);
				}
			}
		}

		/**
		 * @description Unwraps a LIKE string literal, so a simple pattern can map to an operator, ex: CONTAINS
		 * A raw pattern renders as written instead
		 * @param token The raw token string from the query
		 * @return The pattern with escaped single quotes resolved, or the parsed value if it isn't a string literal
		 */
		private Object parsePattern(String token) {
			String trimmed = token?.trim();
			Boolean isLiteral = trimmed?.startsWith('\'') == true;
			return isLiteral ? this.unwrap(trimmed).replace('\\\'', '\'') : this.parse(token);
		}

		/**
		 * @description Removes a token's enclosing characters, ex: a string literal's quotes or a list's parentheses
		 * @param trimmed The enclosed token
		 * @return The text between the enclosing characters
		 */
		private String unwrap(String trimmed) {
			return trimmed.substring(1, trimmed.length() - 1);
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
