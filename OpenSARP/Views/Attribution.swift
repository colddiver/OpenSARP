import SwiftUI

/// The credits the data licences ask for, shown next to wherever the data appears.
///
/// - Open-Meteo (CC BY 4.0, https://open-meteo.com/en/licence): credit with a link next to any place
///   the data is displayed ("Weather data by Open-Meteo.com"), a link to the licence, and an
///   indication of changes made.
/// - ECCC (Data Server End-use Licence): "Data Source: Environment and Climate Change Canada",
///   with a link to the licence where possible.
/// - CHS (Open Government Licence – Canada): "Contains information licensed under the Open
///   Government Licence – Canada." CHS updates this service less often than its official ENCs, so
///   the credit also says the charts may be out of date.
/// - NOAA Office of Coast Survey: public domain; credited as the source, by community norm.
///
/// No credit implies endorsement by any of them.
enum Attribution {
    static let openMeteo = "[Weather data by Open-Meteo.com](https://open-meteo.com/) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/))"
    static let openMeteoChanges = "OpenSARP interpolates the values in space and time, and removes an estimate of the wave drift from the currents when that option is chosen."
    static let eccc = "Data Source: [Environment and Climate Change Canada](https://eccc-msc.github.io/open-data/licence/readme_en/)"
    /// For the Charts manager, under the CHS switch.
    static let chs = "Contains information licensed under the [Open Government Licence – Canada](https://open.canada.ca/en/open-government-licence-canada). " + chsCaution
    private static let chsCaution = "Not for navigation: the service is updated less often than the official CHS charts and may be out of date, and it does not meet the requirements of Canada's Navigation Safety Regulations, 2020. Not endorsed by the Canadian Hydrographic Service."
    static let noaa = "NOAA chart: NOAA Office of Coast Survey. Not for navigation."

    /// Plain text for the PDF report, where links can't be tapped.
    static let openMeteoPlain = "Weather data by Open-Meteo.com (https://open-meteo.com/), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). " + openMeteoChanges
    static let ecccPlain = "Data Source: Environment and Climate Change Canada (licence: https://eccc-msc.github.io/open-data/licence/readme_en/)."
    static let chsPlain = "CHS chart: contains information licensed under the Open Government Licence – Canada (https://open.canada.ca/en/open-government-licence-canada). " + chsCaution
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

    /// A map snapshot to share, with the credits in a strip below it: the snapshot holds only the
    /// map view, and the licences ask for the credit wherever the data goes.
    static func credited(_ image: UIImage, _ lines: [String]) -> UIImage {
        guard !lines.isEmpty else { return image }
        let margin: CGFloat = 8
        let text = lines.joined(separator: "\n") as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.black]
        let width = image.size.width - 2 * margin
        let height = ceil(text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                            options: .usesLineFragmentOrigin, attributes: attrs, context: nil).height)
        let size = CGSize(width: image.size.width, height: image.size.height + height + 2 * margin)
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            image.draw(at: .zero)
            text.draw(with: CGRect(x: margin, y: image.size.height + margin, width: width, height: height),
                      options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
        }
    }

    private static let openMeteoShort = "[Weather data by Open-Meteo.com](https://open-meteo.com/) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)"
    private static let chsShort = "CHS chart · [Open Government Licence – Canada](https://open.canada.ca/en/open-government-licence-canada) · May be out of date · Not for navigation"
}

/// Data and chart credits in the corner of the map, for the layers on screen. Apple requires
/// MapKit's logo and Legal link, bottom left, to stay visible: the credits sit beside them when
/// they fit on single lines, and above them otherwise.
struct MapAttribution: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let lines = Attribution.forMap(model)
        if !lines.isEmpty {
            ViewThatFits(in: .horizontal) {
                credits(lines).padding(.leading, Self.appleMapsWidth)
                credits(lines).padding(.bottom, Self.appleMapsHeight)
            }
        }
    }

    /// Room for MapKit's logo and Legal link.
    private static let appleMapsWidth: CGFloat = 100
    private static let appleMapsHeight: CGFloat = 24

    private func credits(_ lines: [String]) -> some View {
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
