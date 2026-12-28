---
name: a2ui-health
description: UI component catalog signatures for a2ui-health. Use when building a2ui-health
  user interface components.
metadata:
  protocol_version: '1.0'
  inference_format: express
  catalogs:
  - a2ui-health
  catalog_id: https://health-expert.dev/catalogs/a2ui-health/catalog.json
---

## Positional Component Signatures

Use these exact positional signatures to instantiate components. Do not output property keys:
• AdviceCard(title, body, tag?, weight? (static), accessibility? (static))
  - Description: One piece of lifestyle advice, presented as a card.
  - title: The advice in one line, e.g. '动起来'.
  - body: One or two sentences of what to do and why.
  - tag: The domain: 运动, 睡眠, 饮食, 饮水, 健康, ... Drives the icon and colour.
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
  - accessibility: Assistive technology: {label, description, live, hidden}.
• Button(child (static), variant? (static), action (static), weight? (static), checks? (static))
  - child: The ID of the child component. Use a 'Text' component for a labeled button. Only use an 'Icon' if the requirements explicitly ask for an icon-only button.
  - variant: A hint for the button style. If omitted, a default button style is used. 'primary' indicates this is the main call-to-action button. 'borderless' means the button has no visual border or background, making its child content appear like a clickable link. Must be one of: 'default', 'primary', 'borderless'
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• CheckBox(label, value, weight? (static), checks? (static))
  - label: The text to display next to the checkbox.
  - value: The current state of the checkbox (true for checked, false for unchecked).
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• ChoicePicker(label?, variant? (static), options (static), value, displayStyle? (static), filterable? (static), weight? (static), checks? (static))
  - Description: A component that allows selecting one or more options from a list.
  - label: The label for the group of options.
  - variant: A hint for how the choice picker should be displayed and behave. Must be one of: 'multipleSelection', 'mutuallyExclusive'
  - options: The list of available options to choose from.
    List of maps keys:
    * label - The text to display for this option.
    * value - The stable value associated with this option.
  - value: The list of currently selected values. This should be bound to a string array in the data model.
  - displayStyle: The display style of the component. Must be one of: 'checkbox', 'chips'
  - filterable: If true, displays a search input to filter the options.
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• Column(children, justify? (static), align? (static), weight? (static))
  - Description: A layout component that arranges its children vertically. To create a grid layout, nest Rows within this Column.
  - children: Defines the children. Use an array of strings for a fixed set of children, or a template object to generate children from a data list. Children cannot be defined inline, they must be referred to by ID.
  - justify: Defines the arrangement of children along the main axis (vertically). Use 'spaceBetween' to push items to the edges (e.g. header at top, footer at bottom), or 'start'/'end'/'center' to pack them together. Must be one of: 'center', 'end', 'spaceAround', 'spaceBetween', 'spaceEvenly', 'start', 'stretch'
  - align: Defines the alignment of children along the cross axis (horizontally). This is similar to the CSS 'align-items' property. Must be one of: 'start', 'center', 'end', 'stretch'
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• GoalProgress(label, current, target, unit?, weight? (static), accessibility? (static))
  - Description: How far along a daily goal is. `current` and `target` are numbers; bind them to /health and /health/goals.
  - label: What the goal is about, e.g. '步数目标'.
  - current: Where the record stands now.
  - target: The goal, e.g. 8000 steps.
  - unit: The unit, e.g. '步' or '杯'.
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
  - accessibility: Assistive technology: {label, description, live, hidden}.
• List(children, direction? (static), align? (static), weight? (static))
  - children: Defines the children. Use an array of strings for a fixed set of children, or a template object to generate children from a data list.
  - direction: The direction in which the list items are laid out. Must be one of: 'vertical', 'horizontal'
  - align: Defines the alignment of children along the cross axis. Must be one of: 'start', 'center', 'end', 'stretch'
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• MetricCard(label, value, unit?, delta?, weight? (static), accessibility? (static))
  - Description: One number that matters, sized for a dashboard grid. Home-surface staple: steps, sleep hours, resting heart rate, water.
  - label: What the number is, e.g. '步数'.
  - value: The number as a display string, e.g. '8432'. Bind it to /health so the host keeps it current.
  - unit: The unit, e.g. '步', '小时', 'bpm', '杯'.
  - delta: Change since yesterday, preformatted, e.g. '+1200 步' or '−0.5 小时'. Optional.
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
  - accessibility: Assistive technology: {label, description, live, hidden}.
• Row(children, justify? (static), align? (static), weight? (static))
  - Description: A layout component that arranges its children horizontally. To create a grid layout, nest Columns within this Row.
  - children: Defines the children. Use an array of strings for a fixed set of children, or a template object to generate children from a data list. Children cannot be defined inline, they must be referred to by ID.
  - justify: Defines the arrangement of children along the main axis (horizontally). Use 'spaceBetween' to push items to the edges, or 'start'/'end'/'center' to pack them together. Must be one of: 'center', 'end', 'spaceAround', 'spaceBetween', 'spaceEvenly', 'start', 'stretch'
  - align: Defines the alignment of children along the cross axis (vertically). This is similar to the CSS 'align-items' property, but uses camelCase values (e.g., 'start'). Must be one of: 'start', 'center', 'end', 'stretch'
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• SleepReport(heading? (static))
  - Description: Last night's sleep as one card, bound to /health.
    
    Binds bedtime, wakeup, duration and quality at /health, so it fills in as
    soon as `log_sleep` runs and stays current by data alone.
  - heading: Optional line above the card, e.g. '昨晚睡得怎么样'. Defaults to '睡眠报告'.
• SleepSummary(bedtime?, wakeup?, duration?, quality?, weight? (static), accessibility? (static))
  - Description: Last night's sleep on one card: when, how long, how good. Bind the fields to /health so `log_sleep` fills it in.
  - bedtime: When the person went to bed, e.g. '23:40'.
  - wakeup: When the person woke up, e.g. '07:10'.
  - duration: Hours slept, e.g. '7.5 小时'.
  - quality: How the person felt the night was: 'good', 'fair' or 'poor'. Bind it to /health/sleepQuality.
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
  - accessibility: Assistive technology: {label, description, live, hidden}.
• Slider(label?, min? (static), max (static), value, steps? (static), weight? (static), checks? (static))
  - label: The label for the slider.
  - min: The minimum value of the slider.
  - max: The maximum value of the slider.
  - value: The current value of the slider.
  - steps: The number of discrete divisions in the slider range. If specified, the slider will snap to discrete values.
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• StepsGoal(heading? (static))
  - Description: The steps goal as a progress bar, bound to /health.
    
    Binds the current count and the goal at /health, so a logged step count
    moves the bar without a redraw.
  - heading: Optional line above the bar, e.g. '今天的步数'. Defaults to '步数目标'.
• Text(text, variant? (static), weight? (static))
  - text: The text content to display. While simple Markdown formatting is supported (i.e. without HTML, images, or links), utilizing dedicated UI components is generally preferred for a richer and more structured presentation.
  - variant: A hint for the base text style. Must be one of: 'caption', 'body'
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• TextField(label, value?, placeholder?, variant? (static), weight? (static), checks? (static))
  - label: The text label for the input field.
  - value: The value of the text field.
  - placeholder: The placeholder text for the input field.
  - variant: The type of input field to display. Must be one of: 'longText', 'number', 'shortText', 'obscured'
  - weight: The relative weight of this component within a Row or Column. This is similar to the CSS 'flex-grow' property. Note: this may ONLY be set when the component is a direct descendant of a Row or Column.
• TodayOverview(heading? (static))
  - Description: The standing home panel: today's metrics as cards, bound to /health.
    
    Binds the record at /health, so draw it once and it stays current by data
    alone: a logged metric reaches it in one `updateDataModel`, no redraw. The
    cards show steps, sleep, resting heart rate and water, plus the steps and
    water goals as progress bars. A card with no value yet shows a dash.
  - heading: Optional line above the cards, e.g. '你的今日概览'. Defaults to '今日概览'.

## Positional Function Signatures

Use these exact positional signatures to instantiate check rules or logic functions:
• equals(a, b)
  - Description: Returns true when the two values are equal, compared as text. For marking a list row chosen: selected=equals(a: ${id}, b: ${/trip/selectedFlight}).
  - a: The first value, usually the row's own id.
  - b: The second value, usually what the trip recorded.
• formatCurrency(value, currency, decimals?, grouping?)
  - Description: Formats a number as a currency string.
  - value: The monetary amount.
  - currency: The ISO 4217 currency code (e.g., 'USD', 'EUR').
  - decimals: Optional. The number of decimal places to show. Defaults to 0 or 2 depending on locale.
  - grouping: Optional. If true, uses locale-specific grouping separators (e.g. '1,000'). If false, returns raw digits (e.g. '1000'). Defaults to true.
• formatDate(value, format)
  - Description: Formats a timestamp into a string using a pattern.
  - value: The date to format.
  - format: A Unicode TR35 date pattern string.

Token Reference:
- Year: 'yy' (26), 'yyyy' (2026)
- Month: 'M' (1), 'MM' (01), 'MMM' (Jan), 'MMMM' (January)
- Day: 'd' (1), 'dd' (01), 'E' (Tue), 'EEEE' (Tuesday)
- Hour (12h): 'h' (1-12), 'hh' (01-12) - requires 'a' for AM/PM
- Hour (24h): 'H' (0-23), 'HH' (00-23) - Military Time
- Minute: 'mm' (00-59)
- Second: 'ss' (00-59)
- Period: 'a' (AM/PM)

Examples:
- 'MMM dd, yyyy' -> 'Jan 16, 2026'
- 'HH:mm' -> '14:30' (Military)
- 'h:mm a' -> '2:30 PM'
- 'EEEE, d MMMM' -> 'Friday, 16 January'
• formatNumber(value, decimals?, grouping?)
  - Description: Formats a number with the specified grouping and decimal precision.
  - value: The number to format.
  - decimals: Optional. The number of decimal places to show. Defaults to 0 or 2 depending on locale.
  - grouping: Optional. If true, uses locale-specific grouping separators (e.g. '1,000'). If false, returns raw digits (e.g. '1000'). Defaults to true.
• formatString(value)
  - Description: Performs string interpolation of data model values and other functions in the catalog functions list and returns the resulting string. The value string can contain interpolated expressions in the `${expression}` format. Supported expression types include: JSON Pointer paths to the data model (e.g., `${/absolute/path}` or `${relative/path}`), and renderer-side function calls (e.g., `${now()}`). Function arguments must be named (e.g., `${formatDate(value:${/currentDate}, format:'MM-dd')}`). To include a literal `${` sequence, escape it as `\${`.
• openUrl(url)
  - Description: Opens the specified URL in a browser or handler (requires user activation). This function has no return value.
  - url: The URL to open.
• pluralize(value, zero?, one?, two?, few?, many?, other)
  - Description: Returns a localized string based on the Common Locale Data Repository (CLDR) plural category of the count (zero, one, two, few, many, other). Requires an 'other' fallback. For English, just use 'one' and 'other'.
  - value: The numeric value used to determine the plural category.
  - zero: String for the 'zero' category (e.g., 0 items).
  - one: String for the 'one' category (e.g., 1 item).
  - two: String for the 'two' category (used in Arabic, Welsh, etc.).
  - few: String for the 'few' category (e.g., small groups in Slavic languages).
  - many: String for the 'many' category (e.g., large groups in various languages).
  - other: The default/fallback string (used for general plural cases).

## Catalog Instructions

Health components carry meaning the layout primitives do not:

- Prefer a health component to one assembled from Row, Column and Text: today's numbers are MetricCards, a goal's standing a GoalProgress, sleep a SleepSummary, advice an AdviceCard.
- Numbers the person reported are bound at /health (e.g. /health/steps); goals at /health/goals. Bind the values rather than typing them, so the host keeps them current.
- Units are display strings ('步', '小时', 'bpm', '杯', 'kg').
- Give every pressable component an accessibility label that reads as a sentence.
- One job per surface.

### Examples:

<a2ui>
surface("inline-1")
root = Column([card, quick], _, "stretch")
card = MetricCard("步数", $/health/steps, "步")
quick = Button(quick_label, "primary", Event("quickLog", {kind: "steps", value: 5000, unit: "步"}))
quick_label = Text("记 5000 步")
</a2ui>

<a2ui>
surface("inline-1")
root = Column([heading, sleep], _, "stretch")
heading = Text("### 睡眠报告")
sleep = SleepSummary($/health/bedtime, $/health/wakeup, $/health/sleepHours, $/health/sleepQuality)
</a2ui>

<a2ui>
surface("inline-1")
root = Column([heading, steps, water], _, "stretch")
heading = Text("### 今日目标")
steps = GoalProgress("步数目标", $/health/steps, $/health/goals/steps, "步")
water = GoalProgress("饮水目标", $/health/waterCups, $/health/goals/waterCups, "杯")
</a2ui>

<a2ui>
surface("home")
root = Column([heading, row1, row2, goal_steps, goal_water], _, "stretch")
heading = Text("### 今日概览")
row1 = Row([steps, sleep], _, "stretch")
row2 = Row([heart, water], _, "stretch")
steps = MetricCard("步数", $/health/steps, "步")
sleep = MetricCard("睡眠", $/health/sleepHours, "小时")
heart = MetricCard("静息心率", $/health/heartRate, "bpm")
water = MetricCard("饮水", $/health/waterCups, "杯")
goal_steps = GoalProgress("步数目标", $/health/steps, $/health/goals/steps, "步")
goal_water = GoalProgress("饮水目标", $/health/waterCups, $/health/goals/waterCups, "杯")
</a2ui>
