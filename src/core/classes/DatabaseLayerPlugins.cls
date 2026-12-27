/** @description Loads the DML, email, and SOQL plugins that DatabaseLayerParameter__mdt records register */
public class DatabaseLayerPlugins {
	// **** CONSTANTS **** //
	/** @description The DatabaseLayerParameter__mdt that names the DML plugin's class */
	private static final String DML_PLUGIN_PARAMETER = 'DmlPreAndPostProcessor';
	/** @description The DatabaseLayerParameter__mdt that names the email plugin's class */
	private static final String EMAIL_PLUGIN_PARAMETER = 'EmailPreAndPostProcessor';
	/** @description The DatabaseLayerParameter__mdt that names the SOQL plugin's class */
	private static final String SOQL_PLUGIN_PARAMETER = 'SoqlPreAndPostProcessor';

	// **** PUBLIC **** //
	/**
	 * @description The DML pre and post processor registered by the DmlPreAndPostProcessor parameter, or null
	 * Tests set it directly to register a plugin without a parameter
	 */
	@TestVisible
	public Dml.PreAndPostProcessor Dml { get; private set; }
	/**
	 * @description The email pre and post processor registered by the EmailPreAndPostProcessor parameter, or null
	 * Tests set it directly to register a plugin without a parameter
	 */
	@TestVisible
	public Emails.PreAndPostProcessor Emails { get; private set; }
	/**
	 * @description The SOQL pre and post processor registered by the SoqlPreAndPostProcessor parameter, or null
	 * Tests set it directly to register a plugin without a parameter
	 */
	@TestVisible
	public Soql.PreAndPostProcessor Soql { get; private set; }

	/** @description Loads the plugins the parameters name; tests call it again after mocking a parameter */
	public void init() {
		DatabaseLayer.Utils?.resetParameters();
		Map<String, Object> pluginsByClassName = new Map<String, Object>{};
		Object dmlPlugin = this.loadPlugin(DML_PLUGIN_PARAMETER, pluginsByClassName);
		Object emailPlugin = this.loadPlugin(EMAIL_PLUGIN_PARAMETER, pluginsByClassName);
		Object soqlPlugin = this.loadPlugin(SOQL_PLUGIN_PARAMETER, pluginsByClassName);
		// Skips a plugin of the wrong type, since a TypeException here would break every DatabaseLayer call
		this.Dml = (dmlPlugin instanceof Dml.PreAndPostProcessor) ? (Dml.PreAndPostProcessor) dmlPlugin : null;
		this.Emails = (emailPlugin instanceof Emails.PreAndPostProcessor)
			? (Emails.PreAndPostProcessor) emailPlugin
			: null;
		this.Soql = (soqlPlugin instanceof Soql.PreAndPostProcessor) ? (Soql.PreAndPostProcessor) soqlPlugin : null;
	}

	/**
	 * @description Initializes a plugin instance based on a named DatabaseLayerParameter__mdt record
	 * A plugin that fails to load is skipped with a warning, so a bad parameter can't break every operation
	 * @param parameterName The DeveloperName of the parameter containing the plugin class name
	 * @return The instantiated plugin object, or null if initialization fails
	 */
	public Object initPlugin(String parameterName) {
		String className;
		try {
			className = DatabaseLayer.Utils?.getParameter(parameterName);
			return (className != null) ? Type.forName(className)?.newInstance() : null;
		} catch (Exception error) {
			this.logInvalidPlugin(parameterName, className, error);
			return null;
		}
	}

	// **** PRIVATE **** //
	/**
	 * @description Loads the plugin a parameter names, reusing the instance of an earlier parameter with the same class
	 * One instance serves every parameter that names the same class, so it loads, and warns, once
	 * @param parameterName The DeveloperName of the parameter containing the plugin class name
	 * @param pluginsByClassName The plugins loaded so far, keyed by lowercase class name
	 * @return The plugin, or null if it fails to load
	 */
	private Object loadPlugin(String parameterName, Map<String, Object> pluginsByClassName) {
		String className = DatabaseLayer.Utils?.getParameter(parameterName);
		// Lowercase, since Apex class names ignore case but map keys don't
		String key = className?.toLowerCase();
		Boolean isLoaded = pluginsByClassName?.containsKey(key);
		Object plugin = isLoaded ? pluginsByClassName?.get(key) : this.initPlugin(parameterName);
		pluginsByClassName?.put(key, plugin);
		return plugin;
	}

	/**
	 * @description Warns in the debug log that a parameter's plugin failed to load and was skipped
	 * @param parameterName The DeveloperName of the parameter that names the plugin
	 * @param className The class name the parameter holds
	 * @param error Why the plugin failed to load
	 */
	private void logInvalidPlugin(String parameterName, String className, Exception error) {
		String source = DatabaseLayerPlugins.class.getName();
		String message = source + ': Invalid "' + parameterName + '": "' + className + '". Details: ' + error;
		System.debug(System.LoggingLevel.WARN, message);
	}
}
