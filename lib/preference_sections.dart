import 'package:material_ui/material_ui.dart';

import 'settings.dart';

// Settings shown both on the Settings page and in the first start screens.

// Which country the app is used in.
class CountrySection extends StatelessWidget {
  const CountrySection({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Country', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          DropdownButton<String>(
            isExpanded: true,
            value: settings.country,
            items: [
              for (final option in countryOptions)
                DropdownMenuItem(value: option.code, child: Text(option.name)),
            ],
            onChanged: (value) {
              if (value != null) settings.setCountry(value);
            },
          ),
          const SizedBox(height: 8),
          Text(
            'MOT, vehicle tax and the insurance check only show for the '
            'United Kingdom. Changing this leaves your units and currency as '
            'they are.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

// Metric or imperial.
class UnitsSection extends StatelessWidget {
  const UnitsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Units', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Metric')),
              ButtonSegment(value: true, label: Text('Imperial')),
            ],
            selected: {settings.imperial},
            onSelectionChanged: (selection) =>
                settings.setImperial(selection.first),
          ),
          const SizedBox(height: 12),
          Text(
            settings.imperial
                ? 'Distances in miles, consumption in MPG (imperial gallons).'
                : 'Distances in kilometres, consumption in L/100km.',
          ),
          const SizedBox(height: 8),
          Text(
            'Fuel is always entered in litres. Your data is stored in '
            'kilometres, so switching units never changes what is saved.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

// Which currency symbol to show.
class CurrencySection extends StatelessWidget {
  const CurrencySection({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Currency', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          DropdownButton<String>(
            isExpanded: true,
            value: settings.currency,
            items: [
              for (final option in currencyOptions)
                DropdownMenuItem(
                  value: option.symbol,
                  child: Text(option.name),
                ),
            ],
            onChanged: (value) {
              if (value != null) settings.setCurrency(value);
            },
          ),
          const SizedBox(height: 8),
          Text(
            'This only changes how amounts are shown. Nothing is converted.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
