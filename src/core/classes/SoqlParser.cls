/**
 * @description Parses SOQL query strings into structured {@link Soql.Builder} representations.
 * Handles all standard SOQL clauses including SELECT, FROM, WHERE, GROUP BY, HAVING, ORDER BY,
 * LIMIT, OFFSET, USING SCOPE, WITH, FOR, and ALL ROWS.
 */
@SuppressWarnings(
	'PMD.CognitiveComplexity,PMD.CyclomaticComplexity,PMD.ExcessiveClassLength,PMD.PropertyNamingConventions'
)
public class SoqlParser {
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
	/** @description SOQL operator symbols in matching order: longer and multi-word tokens first, so `NOT IN` isn't read as `IN` */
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
	/** @description Maps each non-LIKE operator symbol to its {@link Soql.Operator}; LIKE patterns resolve separately */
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
	/**
	 * @description Parses a SOQL query string and applies the parsed clauses to the given builder
	 * @param builder The {@link Soql.Builder} to populate with parsed clauses
	 * @param str The SOQL query string to parse
	 */
	public void parse(Soql.Builder builder, String str) {
		try {
			Map<String, Integer> positions = new SoqlParser.Scanner(str)?.scan();
			SoqlParser.ParseContext ctx = new SoqlParser.ParseContext(str, positions);
			this.applyParsers(builder, ctx);
		} catch (Exception error) {
			String msg = 'Invalid query: ' + str + '\n' + error + '\n' + error?.getStackTraceString();
			throw new System.QueryException(msg);
		}
	}

	/**
	 * @description Dispatches each SOQL clause to its corresponding parse method.
	 * @param builder The {@link Soql.Builder} to populate
	 * @param ctx The {@link SoqlParser.ParseContext} containing the query string and keyword positions
	 */
	private void applyParsers(Soql.Builder builder, SoqlParser.ParseContext ctx) {
		this.parseSelect(builder, this.extractClause(ctx, SELECT_KEYWORD));
		this.parseFrom(builder, this.extractClause(ctx, FROM_KEYWORD));
		this.parseWhere(builder, this.extractClause(ctx, WHERE_KEYWORD));
		this.parseGroupBy(builder, this.extractClause(ctx, GROUP_BY_KEYWORD));
		this.parseHaving(builder, this.extractClause(ctx, HAVING_KEYWORD));
		this.parseOrderBy(builder, this.extractClause(ctx, ORDER_BY_KEYWORD));
		this.parseLimit(builder, this.extractClause(ctx, LIMIT_KEYWORD));
		this.parseOffset(builder, this.extractClause(ctx, OFFSET_KEYWORD));
		this.parseUsingScope(builder, this.extractClause(ctx, USING_SCOPE_KEYWORD));
		this.parseWith(builder, this.extractClause(ctx, WITH_KEYWORD));
		this.parseFor(builder, this.extractClause(ctx, FOR_KEYWORD));
		if (ctx?.positions?.containsKey(ALL_ROWS_KEYWORD) == true) {
			this.parseAllRows(builder);
		}
	}

	/**
	 * @description Builds an {@link Soql.Aggregation} from a function call token such as
	 * {@code COUNT(Id) cnt}.
	 * @param token The raw aggregation token
	 * @return The constructed {@link Soql.Aggregation}
	 */
	private Soql.Aggregation buildAggregation(String token) {
		String upper = token.toUpperCase();
		Integer openParen = upper.indexOf('(');
		Integer closeParen = this.findMatchingParen(token, openParen);
		String functionName = upper.substring(0, openParen)?.trim();
		Soql.Function func = this.getFunctionByName(functionName);
		String field = token?.substring(openParen + 1, closeParen)?.trim();
		Soql.Aggregation agg = new Soql.Aggregation(func, field);
		String alias = token?.substring(closeParen + 1)?.trim();
		agg?.withAlias(alias);
		return agg;
	}

	/**
	 * @description Extracts the text of a clause by slicing between the start of {@code keyword}
	 * and the start of the next keyword, trimming the keyword name and surrounding whitespace.
	 * @param ctx The {@link SoqlParser.ParseContext} holding the query and positions
	 * @param keyword The keyword whose clause content to extract
	 * @return The trimmed clause text, or an empty string if the keyword is absent
	 */
	private String extractClause(SoqlParser.ParseContext ctx, String keyword) {
		Integer startPos = ctx.positions?.get(keyword);
		if (startPos != null) {
			String nextKeyword = this.getNextKeyword(ctx.positions, keyword);
			Integer endPos = this.getClauseEndPos(ctx, nextKeyword);
			return ctx?.queryString?.substring(startPos + keyword?.length(), endPos)?.trim();
		} else {
			return '';
		}
	}

	/**
	 * @description Returns the end position of a clause: the start of {@code nextKeyword} if present,
	 * or the end of the query string if there is no following keyword.
	 * @param ctx The {@link SoqlParser.ParseContext} containing query and positions
	 * @param nextKeyword The keyword immediately following the current clause, or null if none
	 * @return The character index at which the current clause ends
	 */
	private Integer getClauseEndPos(SoqlParser.ParseContext ctx, String nextKeyword) {
		return ctx?.positions?.get(nextKeyword) ?? ctx?.queryString?.length();
	}

	/**
	 * @description Finds the index of the closing parenthesis that matches the opening parenthesis
	 * at {@code openIndex}, accounting for nested parentheses and skipping any inside string literals.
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
	 */
	private Soql.Function getFunctionByName(String name) {
		try {
			return Soql.Function.valueOf(name);
		} catch (Exception error) {
			throw new System.NoSuchElementException('Invalid SOQL Function: ' + name);
		}
	}

	/**
	 * @description Returns the keyword that immediately follows {@code currentKeyword} in the
	 * query, based on character positions.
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
	 */
	private Soql.Scope getScopeByName(String name) {
		try {
			return Soql.Scope.valueOf(name);
		} catch (Exception error) {
			throw new System.NoSuchElementException('Invalid SOQL Scope: ' + name);
		}
	}

	/**
	 * @description Returns true if {@code token} is an aggregation function call (e.g.
	 * {@code COUNT(Id)}).
	 * @param token The SELECT item token to inspect
	 * @return True if the token begins with a known aggregate function name followed by {@code (}
	 */
	private Boolean isAggregation(String token) {
		String upper = token?.toUpperCase();
		Integer parenPos = upper?.indexOf('(');
		if (parenPos <= 0) {
			return false;
		}
		try {
			String functionName = upper?.substring(0, parenPos)?.trim();
			return this.getFunctionByName(functionName) != null;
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
	 * @description Combines parsed criteria under one logic type; a single criteria needs no wrapper.
	 * @param parts The parsed criteria, in query order
	 * @param type The logic type joining them, ex: ALL_CONDITIONS for AND
	 * @return The single criteria, or a {@link Soql.ConditionalLogic} holding all of them
	 */
	private Soql.Criteria joinCriteria(List<Soql.Criteria> parts, Soql.LogicType type) {
		return parts.size() == 1 ? parts[0] : new Soql.ConditionalLogic().setLogicType(type).addCondition(parts);
	}

	/**
	 * @description Sets the ALL ROWS clause on the builder.
	 * @param builder The {@link Soql.Builder} to modify
	 */
	private void parseAllRows(Soql.Builder builder) {
		builder?.setUsage(Soql.Usage.ALL_ROWS);
	}

	/**
	 * @description Adds an aggregation SELECT item to the builder.
	 * @param builder The {@link Soql.Builder} to modify
	 * @param token The raw aggregation token
	 */
	private void parseAggregation(Soql.Builder builder, String token) {
		builder.addSelect(this.buildAggregation(token));
	}

	/**
	 * @description Splits {@code str} on top-level AND tokens and returns a parsed
	 * {@link Soql.Criteria} tree.
	 * @param str The AND expression to parse
	 * @return A single {@link Soql.Condition} or a {@link Soql.ConditionalLogic} with ALL_CONDITIONS
	 */
	private Soql.Criteria parseAndExpr(String str) {
		List<Soql.Criteria> factors = this.parseFactors(str);
		return this.joinCriteria(factors, Soql.LogicType.ALL_CONDITIONS);
	}

	/**
	 * @description Parses a single WHERE/HAVING condition expression of the form
	 * {@code field operator value}.
	 * @param str The condition string to parse
	 * @return A {@link Soql.Condition} representing the parsed condition
	 */
	@TestVisible
	private Soql.Condition parseCondition(String str) {
		for (String op : OPERATOR_PRECEDENCE) {
			Integer opPos = OPERATORS?.findPosition(str, op);
			if (opPos >= 0) {
				String fieldName = str?.substring(0, opPos)?.trim();
				String rawValue = str?.substring(opPos + op.length())?.trim();
				if (op == 'LIKE' || op == 'NOT LIKE') {
					return this.parseLikeCondition(fieldName, op, rawValue);
				}
				Soql.Operator operator = OPERATORS_BY_SYMBOL.get(op);
				Object value = this.parseValue(rawValue);
				return new Soql.Condition(fieldName, operator, value);
			}
		}
		return new Soql.Condition(str, Soql.EQUALS, null);
	}

	/**
	 * @description Parses a LIKE or NOT LIKE condition, routing to the appropriate semantic operator
	 * based on the wildcard pattern in the value. Simple patterns map to existing operators
	 * ({@link Soql.CONTAINS}, {@link Soql.STARTS_WITH}, {@link Soql.ENDS_WITH}); complex patterns
	 * fall back to {@link SoqlParser.RawLikeOperator}.
	 * @param fieldName The field name being compared
	 * @param op The operator symbol ('LIKE' or 'NOT LIKE')
	 * @param rawValue The raw value token from the query string
	 * @return A {@link Soql.Condition} with the appropriate operator and stripped value
	 */
	private Soql.Condition parseLikeCondition(String fieldName, String op, String rawValue) {
		Boolean negated = op == 'NOT LIKE';
		Object parsed = VALUE_PARSER?.parsePattern(rawValue);
		if (parsed instanceof String) {
			String value = (String) parsed;
			String body = value?.removeStart('%')?.removeEnd('%');
			// Those operators escape the body, so a wildcard or escape in it only keeps its meaning in a raw pattern;
			// a body that starts with `:` would render as a bind
			Boolean isSimple = body?.containsNone('%_\\') == true && body?.startsWith(':') == false;
			Boolean leadingWild = isSimple && value?.startsWith('%') == true;
			Boolean trailingWild = isSimple && value?.endsWith('%') == true;
			if (leadingWild && trailingWild) {
				Soql.Operator operator = negated ? Soql.NOT_CONTAINS : Soql.CONTAINS;
				return new Soql.Condition(fieldName, operator, body);
			} else if (trailingWild) {
				Soql.Operator operator = negated ? Soql.NOT_STARTS_WITH : Soql.STARTS_WITH;
				return new Soql.Condition(fieldName, operator, body);
			} else if (leadingWild) {
				Soql.Operator operator = negated ? Soql.NOT_ENDS_WITH : Soql.ENDS_WITH;
				return new Soql.Condition(fieldName, operator, body);
			}
		}
		Soql.Operator operator = new SoqlParser.RawLikeOperator(op);
		Object pattern = VALUE_PARSER?.parse(rawValue);
		return new Soql.Condition(fieldName, operator, pattern);
	}

	/**
	 * @description Parses a raw WHERE/HAVING expression into an AND group, so a condition added later narrows the
	 * results; a top-level OR becomes the group's single child rather than the group itself.
	 * @param str The expression string to wrap
	 * @return A {@link Soql.ConditionalLogic} with ALL_CONDITIONS containing the parsed criteria
	 */
	private Soql.ConditionalLogic parseCriteriaLogic(String str) {
		Boolean hasTopLevelOr = this.splitTopLevelKeyword(str, ' OR ').size() > 1;
		List<Soql.Criteria> children = hasTopLevelOr ? this.parseOrGroup(str) : this.parseFactors(str);
		return new Soql.ConditionalLogic().addCondition(children);
	}

	/**
	 * @description Recursively parses a WHERE/HAVING expression, handling OR at the top level.
	 * @param str The expression string to parse
	 * @return A {@link Soql.Criteria} tree
	 */
	private Soql.Criteria parseExpr(String str) {
		List<Soql.Criteria> andExprs = new List<Soql.Criteria>();
		for (String part : this.splitTopLevelKeyword(str, ' OR ')) {
			Soql.Criteria andExpr = this.parseAndExpr(part);
			andExprs.add(andExpr);
		}
		return this.joinCriteria(andExprs, Soql.LogicType.ANY_CONDITIONS);
	}

	/**
	 * @description Splits {@code str} on top-level AND tokens and parses each factor.
	 * @param str The AND expression to parse
	 * @return The parsed factors, in query order
	 */
	private List<Soql.Criteria> parseFactors(String str) {
		List<Soql.Criteria> factors = new List<Soql.Criteria>();
		for (String part : this.splitTopLevelKeyword(str, ' AND ')) {
			Soql.Criteria factor = this.parseFactor(part);
			factors.add(factor);
		}
		return factors;
	}

	/**
	 * @description Parses an expression with a top-level OR into a list holding just its OR group.
	 * @param str The OR expression to parse
	 * @return A single-item list holding the {@link Soql.ConditionalLogic} with ANY_CONDITIONS
	 */
	private List<Soql.Criteria> parseOrGroup(String str) {
		Soql.Criteria orGroup = this.parseExpr(str);
		return new List<Soql.Criteria>{ orGroup };
	}

	/**
	 * @description Parses a single term: either a parenthesized sub-expression or a leaf
	 * condition.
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
	 * @description Parses a sub-expression wrapped in parentheses, ex: {@code (A = 1 OR B = 2)}, by parsing what is
	 * between them.
	 * @param wrapped The sub-expression, including its outer parentheses
	 * @return A {@link Soql.Criteria} tree
	 */
	private Soql.Criteria parseParenthesizedExpr(String wrapped) {
		String body = wrapped?.substring(1, wrapped?.length() - 1)?.trim();
		return this.parseExpr(body);
	}

	/**
	 * @description Sets the FOR clause on the builder based on the clause value.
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
	 * @description Sets the FROM clause on the builder.
	 * @param builder The {@link Soql.Builder} to modify
	 * @param fromStr The entity name string
	 */
	private void parseFrom(Soql.Builder builder, String fromStr) {
		builder?.setFrom(fromStr);
	}

	/**
	 * @description Parses the GROUP BY clause and adds each field to the builder.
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
	 * @description Parses the HAVING clause into a criteria tree and sets it on the builder.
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
	 * @description Sets the LIMIT clause on the builder.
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
	 * @description Sets the OFFSET clause on the builder.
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
	 * @description Parses the ORDER BY clause and adds each item verbatim to the builder.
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
	 * @description Parses the SELECT clause and registers each item (field, aggregation, or
	 * subquery) on the builder.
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
	 * @description Parses a parenthesized subquery token and registers it as a SELECT item on the
	 * builder. If the subquery body has no FROM clause, it is silently ignored.
	 * @param builder The {@link Soql.Builder} to add the subquery to
	 * @param subqueryStr The parenthesized subquery string, e.g. {@code (SELECT Id FROM Contacts)}
	 */
	private void parseSubquery(Soql.Builder builder, String subqueryStr) {
		String body = subqueryStr?.substring(1, subqueryStr?.length() - 1)?.trim();
		String bodyUpper = body?.toUpperCase();
		Integer fromPos = bodyUpper?.indexOf(' FROM ');
		if (fromPos < 0) {
			return;
		}
		String selectPart = body?.substring(0, fromPos)?.trim();
		String fromPart = body?.substring(fromPos + 6)?.trim();
		if (selectPart?.toUpperCase()?.startsWith('SELECT ') == true) {
			selectPart = selectPart?.substring(7)?.trim();
		}
		String objectName = fromPart?.split(' ')?.get(0);
		Soql.InnerQuery innerQuery = new Soql.InnerQuery(objectName);
		this.parse(innerQuery, 'SELECT ' + selectPart + ' FROM ' + fromPart);
		builder?.addSelect(innerQuery);
	}

	/**
	 * @description Sets the USING SCOPE clause on the builder when the scope name is recognized.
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
	 * @description Parses a raw SOQL value token into an appropriate Apex type (Boolean, Date,
	 * DateTime, Integer, Decimal, or List); a bind or string literal stays as written.
	 * @param token The raw value token from the query
	 * @return The parsed value, or the token as written if no conversion applies
	 */
	@TestVisible
	private Object parseValue(String token) {
		return VALUE_PARSER?.parse(token);
	}

	/**
	 * @description Parses the WHERE clause into a criteria tree and sets it on the builder.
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
	 * @description Sets the WITH clause on the builder.
	 * @param builder The {@link Soql.Builder} to modify
	 * @param withStr The WITH clause value
	 */
	private void parseWith(Soql.Builder builder, String withStr) {
		builder?.setWithClause(withStr);
	}

	/**
	 * @description Splits {@code str} on top-level occurrences of {@code delimiter} (not inside
	 * parentheses or string literals).
	 * @param str The string to split
	 * @param delimiter The delimiter to split on
	 * @return A list of substrings between top-level delimiter occurrences
	 */
	private List<String> splitTopLevelKeyword(String str, String delimiter) {
		List<String> parts = new List<String>();
		Integer lastPos = this.findParts(str, delimiter, parts);
		this.addTrailingPart(str, lastPos, parts);
		return parts;
	}

	/**
	 * @description Scans {@code str} character-by-character, appending each segment before a
	 * top-level {@code delimiter} to {@code parts}.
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
				parts.add(part);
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
	 * @description Appends any remaining segment of {@code str} after the last delimiter to
	 * {@code parts}. If no delimiter was found, appends the entire string.
	 * @param str The original string
	 * @param lastPos The position immediately after the last delimiter found
	 * @param parts The list to append the trailing segment to
	 */
	private void addTrailingPart(String str, Integer lastPos, List<String> parts) {
		if (lastPos < str?.length()) {
			parts.add(str?.substring(lastPos));
		} else if (parts?.isEmpty() == true) {
			parts.add(str);
		}
	}

	// **** INNER **** //
	/**
	 * @description Finds top-level SOQL operator tokens, ex: {@code !=} or {@code NOT IN}, in a condition expression.
	 */
	private class OperatorLexer {
		/**
		 * @description Finds the character index of the first top-level occurrence of {@code operator}
		 * in {@code str}, skipping occurrences inside parentheses or string literals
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
		 * @description Returns true if {@code operator} appears at position {@code i} in {@code str}; a word operator
		 * must also sit at a word boundary, so `IN` isn't read inside a name like `Industry`, while a symbol, ex:
		 * {@code =}, may touch its operands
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
		 * @description Returns true if the substring at position {@code i} is surrounded by whitespace
		 * or string boundaries, ensuring it is a standalone operator token; an opening parenthesis may also
		 * follow, ex: {@code IN(}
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

	/**
	 * @description Holds a parsed query's raw string and keyword position map, used to pass
	 * context through the parse pipeline without excessive parameter lists.
	 */
	private class ParseContext {
		/** @description The raw query string being parsed. */
		private final String queryString;
		/** @description Map of keyword name to its starting character position in the query. */
		private final Map<String, Integer> positions;

		/**
		 * @description Constructs a SoqlParser.ParseContext with the given query and positions.
		 * @param queryString The raw SOQL query string
		 * @param positions The keyword position map produced by {@link SoqlParser.Scanner#scan}
		 */
		private ParseContext(String queryString, Map<String, Integer> positions) {
			this.queryString = queryString;
			this.positions = positions;
		}
	}

	/**
	 * @description Finds the single quotes that open or close SOQL string literals, skipping escaped ones.
	 */
	private class QuoteDetector {
		/**
		 * @description Returns true if the character at position {@code i} in {@code str} is an
		 * unescaped single quote
		 * @param str The string to inspect
		 * @param i The character index to test
		 * @return True if the character is {@code '} and follows an even number of backslashes, which escape each other
		 */
		private Boolean isUnescapedQuote(String str, Integer i) {
			Boolean isQuote = str.charAt(i) == SINGLE_QUOTE;
			return isQuote && this.hasEvenBackslashesBefore(str, i);
		}

		/**
		 * @description Returns true if an even number of consecutive backslashes, including none, precede position
		 * {@code i} in {@code str}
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

	/**
	 * @description Stateful scanner that walks a SOQL query string character-by-character
	 * and records the starting position of each top-level keyword.
	 */
	private class Scanner {
		/** @description Map of recognized SOQL keyword to its starting character index in the query */
		private final Map<String, Integer> positions;
		/** @description The raw query string being scanned; keywords match it case-insensitively */
		private final String rawQuery;
		/** @description Tracks whether each character sits inside a string literal or parentheses */
		private final SoqlParser.TopLevelTracker tracker;

		/**
		 * @description Constructs a SoqlParser.Scanner for the given query string.
		 * @param queryString The SOQL query string to scan
		 */
		private Scanner(String queryString) {
			this.positions = new Map<String, Integer>();
			this.rawQuery = queryString;
			this.tracker = new SoqlParser.TopLevelTracker();
		}

		/**
		 * @description Walks the query and returns a map of keyword to character position.
		 * SELECT is always recorded at position 0; all other keywords are detected at top level only, and only where
		 * a keyword could start: the beginning of the query or just after whitespace.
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
		 * @description Attempts to match and record every non-SELECT keyword at position {@code i}.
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
		 * @description Records {@code keyword} at position {@code i} if it has not already been recorded and the
		 * query text matches it there, ignoring case, followed by a word boundary. The cheap checks run before the
		 * substring. Matching the raw query, not an upper-cased copy, keeps indexes aligned: `ß` upper-cases to `SS`.
		 * @param keyword The keyword to attempt to match
		 * @param i The character index to test, already known to follow a word boundary
		 */
		private void tryRecordKeyword(String keyword, Integer i) {
			Integer endIndex = i + keyword.length();
			Boolean isCandidate =
				this.positions?.containsKey(keyword) == false &&
				endIndex <= this.rawQuery.length() &&
				SoqlParser.isTokenBoundary(this.rawQuery, endIndex);
			if (isCandidate && this.rawQuery.substring(i, endIndex).equalsIgnoreCase(keyword)) {
				this.positions?.put(keyword, i);
			}
		}
	}

	/**
	 * @description Tracks string-literal and parenthesis state while a caller walks a SOQL string one character at a
	 * time, so the caller can tell whether a character sits at the top level.
	 */
	private class TopLevelTracker {
		/** @description Whether the walk is currently inside a string literal */
		private Boolean inString = false;
		/** @description The current parenthesis nesting depth */
		private Integer parenDepth = 0;

		/**
		 * @description Updates the state for the character at {@code index}: an unescaped quote toggles string mode,
		 * and a parenthesis outside a string changes the depth.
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
		/**
		 * @description The token, as written
		 */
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

	/**
	 * @description Converts raw SOQL value tokens into their corresponding Apex types.
	 */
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
			return str?.length() >= 10 && str?.contains('T') == true && this.isValidDatePrefix(str?.substring(0, 10));
		}

		/**
		 * @description Validates that the first ten characters of a string form a plausible YYYY-MM-DD date
		 * @param datePrefix The ten-character substring to validate
		 * @return True if the prefix has valid separators and numeric month/day values
		 */
		private Boolean isValidDatePrefix(String datePrefix) {
			if (
				datePrefix?.length() != 10 ||
				datePrefix?.substring(4, 5) != '-' ||
				datePrefix?.substring(7, 8) != '-'
			) {
				return false;
			}
			try {
				Integer month = Integer.valueOf(datePrefix?.substring(5, 7));
				Integer day = Integer.valueOf(datePrefix?.substring(8, 10));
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
		 * @description Parses a datetime string into an Apex {@link DateTime}, keeping the token as written if parsing
		 * fails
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
		 * @description Parses a parenthesized list token into a {@link List} of values,
		 * or keeps the token as written if the list body contains a subquery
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
		 * @description Parses a numeric string as an Integer, then as a Decimal, falling back to the token as written,
		 * ex: a date literal
		 * @param trimmed The numeric string to parse
		 * @return An {@link Integer}, {@link Decimal}, or the token as written
		 */
		private Object parseNumeric(String trimmed) {
			try {
				return Integer.valueOf(trimmed);
			} catch (Exception intErr) {
				try {
					return Decimal.valueOf(trimmed);
				} catch (Exception decErr) {
					return new SoqlParser.VerbatimValue(trimmed);
				}
			}
		}

		/**
		 * @description Unwraps a LIKE string literal, so a simple pattern can map to {@link Soql.CONTAINS},
		 * {@link Soql.STARTS_WITH}, or {@link Soql.ENDS_WITH}; a raw pattern renders as written instead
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
	 * @description Operator for raw LIKE/NOT LIKE expressions where the value already contains
	 * wildcard characters (e.g., {@code '%foo%bar%'}). Unlike {@link Soql.ContainsOperator},
	 * this operator does not add additional wildcard characters around the value.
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
