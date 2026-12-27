import BatteryCore
import SwiftUI

/// 메뉴 막대에 표시되는 내용. 배터리를 표시할 기기가 없으면 앱 아이콘을 보여 준다.
struct BarRoot: View {
    @ObservedObject var battery: BatteryModel
    @ObservedObject var settings: Settings
    @ObservedObject var status: Status

    var body: some View {
        HStack(spacing: 0) {
            if !status.active { icon("exclamationmark.triangle") }
            if battery.snapshot.devices.contains(where: \.isConnected) {
                BarLabel(snapshot: battery.snapshot, style: battery.barStyle)
            } else if status.active {
                icon(settings.enabled ? "cursorarrow.click" : "cursorarrow")
            }
        }
        .fixedSize()
    }
    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 14)).padding(.horizontal, 6)
    }
}

/// 메뉴를 열었을 때 맨 위에 나오는 배터리 목록
struct MenuBatteries: View {
    @ObservedObject var battery: BatteryModel
    var body: some View { DeviceList(snapshot: battery.snapshot, notice: battery.notice) }
}

struct BatteryTab: View {
    @ObservedObject var model: BatteryModel

    var body: some View {
        Form {
            Section("메뉴 막대") {
                Picker("표시 방식", selection: $model.barStyle) {
                    ForEach(BarStyle.allCases) { style in
                        HStack(spacing: 12) {
                            Text(style.title)
                            BarLabel(snapshot: model.snapshot, style: style)
                        }
                        .tag(style)
                    }
                }
                .pickerStyle(.radioGroup)
            }
            Section {
                ForEach(model.snapshot.all.sorted { $0.name < $1.name }) { device in
                    DeviceSettingRow(device: device, isShown: Binding(
                        get: { model.isShown(device.id) }, set: { model.setShown($0, for: device.id) }
                    ), showsHoursLeft: Binding(
                        get: { model.showsHoursLeft(device.id) }, set: { model.setShowsHoursLeft($0, for: device.id) }
                    )) { model.editAppearance(of: device.id, $0) }
                }
                if let notice = model.notice { Note(notice) }
                Note(model.snapshot.all.isEmpty ? "배터리를 읽을 수 있는 무선 기기가 없습니다. 로지텍 수신기로 연결한 기기는 G HUB가 켜져 있어야 합니다."
                                                : "끈 기기는 메뉴 막대, 위젯, 알림에서 빠집니다.")
            } header: { Text("기기") }
            Section("확인 간격") {
                Picker("배터리 확인", selection: $model.refreshMinutes) {
                    ForEach(BatteryModel.refreshChoices, id: \.self) { Text("\($0)분마다").tag($0) }
                }
                Note("메뉴를 열거나 맥이 잠자기에서 깨어나면 간격과 상관없이 바로 확인합니다. 간격이 길면 부족 알림도 그만큼 늦어질 수 있습니다.")
            }
            Section("배터리 기준과 알림") {
                Toggle(isOn: $model.showsLevels) {
                    Text("잔량에 따라 초록, 노랑, 빨강으로 표시")
                    Text(model.showsLevels ? "노란색 기준보다 높으면 초록색입니다." : "부족한 기기만 빨간색으로 표시합니다.").font(.caption)
                }
                PercentField("빨간색으로 표시", suffix: "이하", value: $model.lowThreshold, in: 5...50)
                if model.showsLevels {
                    PercentField("노란색으로 표시", suffix: "이하", value: $model.mediumThreshold,
                                 in: (model.lowThreshold + Snapshot.levelGap)...95)
                }
                PercentField("충전 완료로 표시", suffix: "이상", value: $model.fullThreshold, in: 60...100)
                Toggle("배터리 부족과 충전 완료 알림 받기", isOn: $model.alertsEnabled)
            }
        }
    }
}
