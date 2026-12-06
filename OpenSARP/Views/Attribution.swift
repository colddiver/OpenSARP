import SwiftUI

/// The credits the data licences ask for, shown next to wherever the data appears.
///
/// - Open-Meteo (CC BY 4.0, https://open-meteo.com/en/licence): credit with a link next to any place
///   the data is displayed ("Weather data by Open-Meteo.com"), a link to the licence, and an
///   indication of changes made.
/// - ECCC (Data Server End-use Licence): "Data Source: Environment and Climate Change Canada",
///   with a link to the licence where possible.
/// - CHS (Open Government Licence – Canada): "Contains information licensed under the Open
///   Government Licence – Canada."
/// - NOAA Office of Coast Survey: public domain; credited as the source, by community norm.
///
/// No credit implies endorsement by any of them.
enum Attribution {
    static let openMeteo = "[Weather data by Open-Meteo.com](https://open-meteo.com/) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/))"
    static let openMeteoChanges = "OpenSARP interpolates the values in space and time, and removes an estimate of the wave drift from the currents when that option is chosen."
    static let eccc = "Data Source: [Environment and Climate Change Canada](https://eccc-msc.github.io/open-data/licence/readme_en/)"
    static let chs = "CHS chart: contains information licensed under the [Open Government Licence – Canada](https://open.canada.ca/en/open-government-licence-canada). Not for navigation."
    static let noaa = "NOAA chart: NOAA Office of Coast Survey. Not for navigation."

    /// Plain text for the PDF report, where links can't be tapped.
    static let openMeteoPlain = "Weather data by Open-Meteo.com (https://open-meteo.com/), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). " + openMeteoChanges
    static let ecccPlain = "Data Source: Environment and Climate Change Canada (licence: https://eccc-msc.github.io/open-data/licence/readme_en/)."
    static let chsPlain = "CHS chart: contains information licensed under the Open Government Licence – Canada (https://open.canada.ca/en/open-government-licence-canada). Not for navigation."
    static let noaaPlain = "NOAA chart: NOAA Office of Coast Survey. Not for navigation."

    static func usesOpenMeteo(_ list: [EnvObservation]) -> Bool {
        list.contains { $0.station.hasPrefix(OpenDataSource.stationPrefix) }
    }
    static func usesECCC(_ list: [EnvObservation]) -> Bool {
        list.contains { $0.station.hasPrefix(OpenDataSource.ciopsPrefix) }
    }

    /// Credits for what the map shows now (data layers that are on and online charts).
    static func forMap(_ model: AppModel, plain: Bool = false) -> [String] {
        let o = model.options
        var lines: [String] = []
        if let s = model.scenario {
            let winds = (o.showWind || o.animateWind) ? s.winds : []
            let currents = (o.showCurrents || o.animateCurrents) ? s.currents : []
            if usesOpenMeteo(winds + currents) { lines.append(plain ? openMeteoPlain : openMeteoShort) }
            if usesECCC(currents) { lines.append(plain ? ecccPlain : eccc) }
        }
        if o.showCHSOnline { lines.append(plain ? chsPlain : chsShort) }
        if o.showNOAAOnline { lines.append(plain ? noaaPlain : noaa) }
        return lines
    }

    private static let openMeteoShort = "[Weather data by Open-Meteo.com](https://open-meteo.com/) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)"
    private static let chsShort = "CHS chart · [Open Government Licence – Canada](https://open.canada.ca/en/open-government-licence-canada) · Not for navigation"
}

/// Data and chart credits in the corner of the map, for the layers on screen.
struct MapAttribution: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let lines = Attribution.forMap(model)
        if !lines.isEmpty {
            VStack(alignment: .trailing, spacing: 2) {
                ForEach(lines, id: \.self) { Text(LocalizedStringKey($0)) }
            }
            .font(.caption2)
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
            .padding(8)
        }
    }
}
