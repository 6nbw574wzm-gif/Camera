import Foundation

/// Global localized copy registry for HeartBeatLens.
/// - Every user-facing string uses `String(localized:comment:)` for String Catalog & multi-language automation.
/// - Designed for 60+ global users: short, plain language, high clarity.
/// - App Store Guideline 1.4.1 compliant: strictly wellness-oriented, never claiming camera BP/ECG clinical diagnosis.
enum AppStrings {

    // MARK: - Brand

    enum Brand {
        static var name: String {
            String(localized: "DAXO", comment: "应用品牌名称")
        }
    }

    // MARK: - Bottom Hardware Dock Tabs

    enum Tab {
        static var home: String {
            String(localized: "Home", comment: "底部导航-首页，建议不超过1词")
        }
        static var trends: String {
            String(localized: "Trends", comment: "底部导航-趋势，建议不超过1词")
        }
        static var scan: String {
            String(localized: "SCAN", comment: "底部中央硬件快门按钮文案，全大写简短")
        }
        static var insight: String {
            String(localized: "Insight", comment: "底部导航-健康洞察，建议不超过1词")
        }
        static var report: String {
            String(localized: "Report", comment: "底部导航-医生报告与健康同步，建议不超过1词")
        }
    }

    // MARK: - Common Actions & Formatting

    enum Common {
        static var done: String {
            String(localized: "Done", comment: "通用完成按钮")
        }
        static var close: String {
            String(localized: "Close", comment: "通用关闭按钮")
        }
        static var cancel: String {
            String(localized: "Cancel", comment: "通用取消按钮")
        }
        static var save: String {
            String(localized: "Save", comment: "通用保存按钮")
        }
        static var delete: String {
            String(localized: "Delete", comment: "通用删除按钮")
        }
        static var retry: String {
            String(localized: "Try Again", comment: "通用重试按钮")
        }
        static var on: String {
            String(localized: "On", comment: "开关开启状态")
        }
        static var off: String {
            String(localized: "Off", comment: "开关关闭状态")
        }
        static var today: String {
            String(localized: "Today", comment: "日期-今天")
        }
        static var yesterday: String {
            String(localized: "Yesterday", comment: "日期-昨天")
        }
        static var notAvailable: String {
            String(localized: "—", comment: "无数值占位符")
        }
        static var aiEstimatedBadge: String {
            String(localized: "AI-EST.", comment: "AI推演值强制合规徽章，不可省略")
        }
        static var readOnlyBadge: String {
            String(localized: "Read-Only", comment: "Apple Health只读标识")
        }
        static var vipBadge: String {
            String(localized: "PRO", comment: "会员徽章标签")
        }

        static func daysShort(_ days: Int) -> String {
            String(localized: "\(days)D", comment: "天数简写，例如 7D / 30D / 90D")
        }

        static func daysRange(_ days: Int) -> String {
            String(localized: "\(days) Days", comment: "时间范围完整文案，例如 7 Days / 30 Days")
        }

        static func scansCount(_ count: Int) -> String {
            count == 1
                ? String(localized: "1 scan", comment: "单次扫描计数")
                : String(localized: "\(count) scans", comment: "多次扫描计数")
        }

        static func validScansCount(_ count: Int) -> String {
            count == 1
                ? String(localized: "1 valid scan", comment: "1次有效扫描")
                : String(localized: "\(count) valid scans", comment: "多次有效扫描")
        }

        static func readingsCount(_ count: Int) -> String {
            count == 1
                ? String(localized: "1 reading", comment: "1条读数")
                : String(localized: "\(count) readings", comment: "多条读数")
        }

        static func yearsShort(_ years: Int) -> String {
            String(localized: "\(years) yrs", comment: "年数简写，例如 61 yrs")
        }

        static func yearsBelowAge(_ diff: Int) -> String {
            String(localized: "-\(diff) yrs vs. age", comment: "脉搏年龄低于实际年龄差值，例如 -4 yrs vs. age")
        }

        static func yearsAboveAge(_ diff: Int) -> String {
            String(localized: "+\(diff) yrs vs. age", comment: "脉搏年龄高于实际年龄差值，例如 +3 yrs vs. age")
        }

        static var alignedWithAge: String {
            String(localized: "Matches your age", comment: "脉搏年龄与实际年龄一致")
        }

        static func labelValue(_ label: String, _ value: String) -> String {
            String(localized: "\(label): \(value)", comment: "标签与数值组合格式")
        }

        static func pair(_ left: String, _ right: String) -> String {
            String(localized: "\(left) · \(right)", comment: "两项短信息中点连接格式")
        }
    }

    // MARK: - Units

    enum Units {
        static var bpm: String {
            String(localized: "BPM", comment: "心率单位-每分钟心跳")
        }
        static var ms: String {
            String(localized: "ms", comment: "毫秒单位，用于HRV/RMSSD")
        }
        static var mmHg: String {
            String(localized: "mmHg", comment: "毫米汞柱单位")
        }
        static var kPa: String {
            String(localized: "kPa", comment: "千帕单位")
        }
        static var yrs: String {
            String(localized: "yrs", comment: "年龄单位缩写")
        }
        static var years: String {
            String(localized: "years", comment: "年龄单位全称")
        }
        static var percent: String {
            String(localized: "%", comment: "百分号")
        }
        static var perMin: String {
            String(localized: "/min", comment: "每分钟次数单位，用于呼吸率")
        }
        static var hoursShort: String {
            String(localized: "hrs", comment: "小时单位缩写，用于睡眠时长")
        }
        static var sec: String {
            String(localized: "sec", comment: "秒单位缩写")
        }
        static var cm: String {
            String(localized: "cm", comment: "厘米单位")
        }
        static var kg: String {
            String(localized: "kg", comment: "千克单位")
        }
        static var lb: String {
            String(localized: "lb", comment: "磅单位")
        }
        static var steps: String {
            String(localized: "steps", comment: "步数单位")
        }
    }

    // MARK: - Signal Quality & Data Source

    enum Confidence {
        static var excellent: String {
            String(localized: "Excellent", comment: "信号质量-极佳")
        }
        static var good: String {
            String(localized: "Good", comment: "信号质量-良好")
        }
        static var fair: String {
            String(localized: "Fair", comment: "信号质量-一般")
        }
        static var moderate: String {
            String(localized: "Moderate", comment: "信号质量-偏弱")
        }
        static var low: String {
            String(localized: "Low", comment: "信号质量-低")
        }

        static func localized(forQuality nsqi: Double) -> String {
            if nsqi >= 0.68 { return excellent }
            if nsqi >= 0.48 { return good }
            if nsqi >= 0.30 { return fair }
            return moderate
        }
    }

    enum Source {
        static var fingertip: String {
            String(localized: "Fingertip", comment: "数据来源-指尖光学扫描")
        }
        static var appleHealth: String {
            String(localized: "Apple Health", comment: "数据来源-苹果健康只读同步")
        }
        static var aiModel: String {
            String(localized: "On-device AI Est.", comment: "数据来源-端侧AI估算")
        }
    }

    // MARK: - Home Screen (60+ Minimalist Hardware Dashboard)

    enum Home {
        static var settingsAccessibility: String {
            String(localized: "Settings", comment: "首页右上角设置按钮无障碍朗读文案")
        }
        static var startScanAccessibility: String {
            String(localized: "Start fingertip scan", comment: "底部中央扫描按钮无障碍朗读文案")
        }
        static var lastScanToday: String {
            String(localized: "LAST SCAN · TODAY", comment: "首页LCD顶部状态-今天刚测过")
        }
        static var lastScanReady: String {
            String(localized: "READY TO SCAN", comment: "首页LCD顶部状态-尚未扫描")
        }
        static func lastScanDate(_ formattedDate: String) -> String {
            String(localized: "LAST SCAN · \(formattedDate)", comment: "首页LCD顶部状态-上次扫描日期")
        }
        static var signalLabel: String {
            String(localized: "SIGNAL", comment: "LCD信号强度标签")
        }
        static var ppgLabel: String {
            String(localized: "PPG", comment: "LCD光学脉搏通道标签")
        }
        static var ecgLabel: String {
            String(localized: "ECG", comment: "LCD AI心电波形预览通道标签，须配合AI-EST.徽章")
        }
        static var abpLabel: String {
            String(localized: "ABP", comment: "LCD AI脉压波形预览通道标签，须配合AI-EST.徽章")
        }
        static var emptyLCDPrompt: String {
            String(localized: "Tap SCAN to take your first check", comment: "首页LCD空数据引导，简洁直白")
        }
        static var tapLCDToInspect: String {
            String(localized: "Tap screen to inspect waveforms", comment: "点击LCD查看放大波形提示")
        }

        // 2x2 Hardware Widget Cards
        static var pulseAgeTitle: String {
            String(localized: "VASCULAR AGE", comment: "首页2x2卡片1-脉搏/血管年龄参考")
        }
        static var pressureEstTitle: String {
            String(localized: "PRESSURE", comment: "首页2x2卡片2-AI压力波估算，配合AI-EST.徽章防截断")
        }
        static var recoveryTitle: String {
            String(localized: "RECOVERY", comment: "首页2x2卡片3-恢复力/HRV")
        }
        static var rhythmTitle: String {
            String(localized: "RHYTHM", comment: "首页2x2卡片4-脉搏节律平稳度")
        }

        static func moreScansToUnlock(_ remaining: Int) -> String {
            remaining == 1
                ? String(localized: "1 more scan", comment: "还差1次扫描解锁脉搏年龄")
                : String(localized: "\(remaining) more scans", comment: "还差多次扫描解锁脉搏年龄")
        }

        static var buildingBaseline: String {
            String(localized: "Building baseline", comment: "正在建立个人基线")
        }
        static var estimateUnavailable: String {
            String(localized: "Not available", comment: "本次AI估算不可用")
        }
        static var rhythmSteady: String {
            String(localized: "Steady", comment: "脉搏节律平稳")
        }
        static var rhythmVarying: String {
            String(localized: "Varying", comment: "脉搏节律有波动")
        }
        static var rhythmInsufficient: String {
            String(localized: "Retry", comment: "数据不足建议重测")
        }
        static var tapToScan: String {
            String(localized: "home.lens.tap_to_scan", defaultValue: "TAP TO SCAN")
        }
    }

    // MARK: - Trends Screen

    enum Trends {
        static var title: String {
            String(localized: "Trends", comment: "趋势页导航标题")
        }
        static var metricHeartRate: String {
            String(localized: "Heart Rate", comment: "趋势指标-心率")
        }
        static var metricRecovery: String {
            String(localized: "Recovery", comment: "趋势指标-恢复力RMSSD")
        }
        static var metricPulseAge: String {
            String(localized: "Vascular Age", comment: "趋势指标-血管年龄参考，全App统一命名")
        }
        static var metricPressure: String {
            String(localized: "Pressure", comment: "趋势指标-AI压力推演，简短防截断")
        }
        static var averageLabel: String {
            String(localized: "Average", comment: "周期平均值标签")
        }
        static var yourRangeLabel: String {
            String(localized: "Your range", comment: "个人正常基线区间色带图例")
        }
        static var scanLogTitle: String {
            String(localized: "Scan History", comment: "底部扫描日志列表标题")
        }
        static var emptyTitle: String {
            String(localized: "No scans yet", comment: "趋势页空状态标题")
        }
        static var emptyHint: String {
            String(localized: "Tap SCAN below to record your first check.", comment: "趋势页空状态引导")
        }
        static var needMorePoints: String {
            String(localized: "Save 2+ scans to plot your trend.", comment: "数据点不足以画折线时的简短提示")
        }
        static var appleHealthRefTag: String {
            String(localized: "Apple Health Cuff", comment: "外部苹果健康袖带参考来源标注")
        }
    }

    // MARK: - Insight Screen (Widget-First, Short Plain-Language Copy)

    enum Insight {
        static var title: String {
            String(localized: "Insight", comment: "洞察页导航标题")
        }
        static var recoveryCardTitle: String {
            String(localized: "RECOVERY", comment: "洞察卡片1-恢复力，全App统一命名")
        }
        static var elasticityCardTitle: String {
            String(localized: "VASCULAR AGE", comment: "洞察卡片2-血管年龄，全App统一命名")
        }
        static var rhythmCardTitle: String {
            String(localized: "RHYTHM", comment: "洞察卡片3-节律平稳度与早晚对照，简短清晰")
        }
        static var healthContextTitle: String {
            String(localized: "APPLE HEALTH", comment: "洞察卡片4-苹果健康只读上下文，简短清晰")
        }
        static var morningLabel: String {
            String(localized: "Morning", comment: "早间读数标签")
        }
        static var eveningLabel: String {
            String(localized: "Evening", comment: "晚间读数标签")
        }
        static var sleepLabel: String {
            String(localized: "Last Sleep", comment: "最近主睡眠时长")
        }
        static var restingHRLabel: String {
            String(localized: "Resting HR", comment: "苹果健康真静息心率")
        }
        static var stepsLabel: String {
            String(localized: "Today Steps", comment: "今日步数")
        }
        static var cleanBeatsLabel: String {
            String(localized: "Clean Beats", comment: "有效干净心拍占比")
        }

        // Plain-language ≤ 10 words status notes (non-diagnostic)
        static var recoveryHighNote: String {
            String(localized: "Strong recovery compared with your usual range.", comment: "恢复力高于个人常态的简短大白话")
        }
        static var recoverySteadyNote: String {
            String(localized: "Right in line with your personal average.", comment: "恢复力处于个人常态的简短大白话")
        }
        static var recoveryLowerNote: String {
            String(localized: "Lower than usual. Rest well and check again.", comment: "恢复力偏低时的温和建议")
        }
        static var recoveryNeedDataNote: String {
            String(localized: "Complete a steady scan to see recovery.", comment: "缺少HRV数据提示")
        }

        static var elasticityYoungerNote: String {
            String(localized: "Pulse waveform looks resilient for your age.", comment: "脉搏弹性优于同龄参考")
        }
        static var elasticityAlignedNote: String {
            String(localized: "Pulse pattern matches your age baseline.", comment: "脉搏弹性与同龄基线一致")
        }
        static var elasticityFirmerNote: String {
            String(localized: "Firmer pulse pattern. Track trends over weeks.", comment: "脉搏弹性偏韧时的非诊断提示")
        }
        static func elasticityNeedMoreNote(_ remaining: Int) -> String {
            remaining == 1
                ? String(localized: "1 more valid scan to unlock pulse age.", comment: "还差1次扫描解锁脉搏年龄")
                : String(localized: "\(remaining) more valid scans to unlock pulse age.", comment: "还差多次扫描解锁脉搏年龄")
        }

        static var rhythmSteadyNote: String {
            String(localized: "Beat intervals were regular during this check.", comment: "脉搏间期平稳，严格避免医疗心律诊断")
        }
        static var rhythmVaryingNote: String {
            String(localized: "Beat spacing varied. Repeat while seated and calm.", comment: "脉搏间期波动提示复测")
        }
        static var rhythmNeedMoreNote: String {
            String(localized: "Keep fingertip still for a clearer reading.", comment: "信号伪影较多提示保持静止")
        }

        static var connectHealthHint: String {
            String(localized: "Connect Apple Health in Report to add sleep & resting HR.", comment: "引导去Report页开启只读Apple Health同步")
        }

        static func baselineBuilding(_ current: Int, _ required: Int) -> String {
            String(localized: "\(current) of \(required) scans toward your personal baseline.", comment: "个人基线建立进度")
        }
        static var baselineClose: String {
            String(localized: "Close to your recent personal average.", comment: "最新读数接近个人均值")
        }
        static func baselineAbove(_ pct: Int) -> String {
            String(localized: "\(pct)% above your recent average.", comment: "高于个人均值百分比")
        }
        static func baselineBelow(_ pct: Int) -> String {
            String(localized: "\(pct)% below your recent average.", comment: "低于个人均值百分比")
        }
    }

    // MARK: - Report Tab, Doctor PDF & Apple Health Read-Only Sync

    enum Report {
        static var title: String {
            String(localized: "Report", comment: "医生报告Tab标题")
        }
        static var doctorSummaryTitle: String {
            String(localized: "Doctor Summary", comment: "给医生看的汇总报告主标题")
        }
        static var exportPDF: String {
            String(localized: "Export PDF Report", comment: "底部导出PDF主按钮")
        }
        static var shareSummary: String {
            String(localized: "Share Text Summary", comment: "纯文本摘要分享按钮")
        }
        static var noDataInPeriod: String {
            String(localized: "No scans saved in this period yet.", comment: "所选周期内无记录")
        }
        static var pulseScanComplete: String {
            String(localized: "Scan Complete", comment: "单轮扫描完成页标题")
        }
        static var twoRoundComplete: String {
            String(localized: "2-Round Scan Complete", comment: "双轮扫描完成页标题")
        }
        static var scanAgain: String {
            String(localized: "Scan Again", comment: "结果页再次扫描按钮")
        }
        static var rescanTip: String {
            String(localized: "Rest 1 minute or switch fingertip for best repeatability.", comment: "重测间隔建议，已改为指尖")
        }
        static var pulseProfileTitle: String {
            String(localized: "PULSE PROFILE", comment: "脉搏弹性视觉档位标签")
        }
        static var tierYouthful: String {
            String(localized: "Vital & Resilient", comment: "档位1-活力通透")
        }
        static var tierBalanced: String {
            String(localized: "Balanced Baseline", comment: "档位2-均衡稳态")
        }
        static var tierFirm: String {
            String(localized: "Steady & Firm", comment: "档位3-致密韧性")
        }
        static var tierStiff: String {
            String(localized: "Structured Profile", comment: "档位4-沉稳厚重")
        }
        static var notConverged: String {
            String(localized: "Needs steadier scan", comment: "血管年龄未收敛提示")
        }

        // Apple Health Read-Only Sync Card
        enum HealthSync {
            static var title: String {
                String(localized: "Apple Health", comment: "Apple Health同步卡片标题")
            }
            static var subtitle: String {
                String(localized: "Syncs logged BP, glucose, SpO₂ & heart rate with Apple Health. Never writes camera BP estimates.", comment: "Apple Health双向同步说明，明确绝不回写摄像头AI估算血压")
            }
            static var connectButton: String {
                String(localized: "Connect Apple Health", comment: "首次连接Apple Health按钮")
            }
            static var syncNowButton: String {
                String(localized: "Sync Now", comment: "立即同步按钮")
            }
            static var syncShortButton: String {
                String(localized: "Sync", comment: "紧凑同步按钮")
            }
            static var connectShortButton: String {
                String(localized: "Connect", comment: "紧凑连接按钮")
            }
            static var disconnectButton: String {
                String(localized: "Disconnect", comment: "断开连接按钮")
            }
            static var connectedStatus: String {
                String(localized: "Connected", comment: "已连接状态")
            }
            static var notConnectedStatus: String {
                String(localized: "Not Connected", comment: "未连接状态")
            }
            static func lastSynced(_ formatted: String) -> String {
                String(localized: "Synced \(formatted)", comment: "上次同步时间")
            }
            static var stageAuthorizing: String {
                String(localized: "Requesting read access...", comment: "同步阶段1-请求只读权限")
            }
            static var stageImporting: String {
                String(localized: "Reading health context...", comment: "同步阶段2-读取健康上下文")
            }
            static var stageUploading: String {
                String(localized: "report.healthsync.stage_uploading", defaultValue: "Syncing to Apple Health…")
            }
            static func stageCompleted(_ count: Int) -> String {
                String(localized: "Updated \(count) health records", comment: "同步完成且有更新")
            }
            static var stageUpToDate: String {
                String(localized: "Up to date", comment: "同步完成且已是最新")
            }
            static var unavailableHint: String {
                String(localized: "Apple Health is unavailable on this device or access was not granted.", comment: "设备不支持或未授权时的友好提示，不暴露技术报错")
            }
            static var generalErrorHint: String {
                String(localized: "Could not refresh Apple Health right now. Please try again.", comment: "同步失败通用友好提示")
            }
        }

        // Printable White-Paper PDF Strings
        enum PDF {
            static var title: String {
                String(localized: "Cardiovascular Wellness Report", comment: "打印版PDF主标题，合规Wellness定位")
            }
            static func documentHeader(days: Int) -> String {
                String(localized: "\(days)-Day Wellness Summary", comment: "PDF文档元信息标题")
            }
            static var periodLabel: String {
                String(localized: "Period", comment: "PDF周期标签")
            }
            static var generatedLabel: String {
                String(localized: "Generated", comment: "PDF生成日期标签")
            }
            static var profileLabel: String {
                String(localized: "Profile", comment: "PDF用户画像行标签")
            }
            static var totalScansLabel: String {
                String(localized: "Fingertip Scans", comment: "PDF指尖扫描总次数")
            }
            static var sectionOpticalSummary: String {
                String(localized: "OPTICAL FINGERTIP PULSE SUMMARY", comment: "PDF板块1-指尖光学脉搏汇总")
            }
            static var sectionAIEstimateSummary: String {
                String(localized: "ON-DEVICE AI WAVEFORM ESTIMATES (NON-CLINICAL)", comment: "PDF板块2-端侧AI估算隔离区")
            }
            static var sectionHealthContext: String {
                String(localized: "APPLE HEALTH CONTEXT (READ-ONLY)", comment: "PDF板块3-苹果健康只读上下文")
            }
            static var sectionScanLog: String {
                String(localized: "SCAN LOG", comment: "PDF板块4-扫描明细表")
            }
            static var avgHRLabel: String {
                String(localized: "Avg Heart Rate", comment: "PDF平均心率")
            }
            static var avgHRVLabel: String {
                String(localized: "Avg Recovery (RMSSD)", comment: "PDF平均恢复力")
            }
            static var pulseAgeLabel: String {
                String(localized: "Vascular Age", comment: "PDF血管年龄参考，全App统一命名")
            }
            static var morningLabel: String {
                String(localized: "Morning", comment: "PDF早间均值")
            }
            static var eveningLabel: String {
                String(localized: "Evening", comment: "PDF晚间均值")
            }
            static var daysLoggedLabel: String {
                String(localized: "Days", comment: "PDF测量天数")
            }
            static var rhythmLabel: String {
                String(localized: "Rhythm", comment: "PDF脉搏规律度")
            }
            static var aiPressureAvgLabel: String {
                String(localized: "AI Pressure Est.", comment: "PDF AI压力推演均值")
            }
            static var cuffBPReferenceLabel: String {
                String(localized: "Apple Health BP (External Cuff)", comment: "PDF苹果健康外部袖带血压参考")
            }
            static var colDate: String {
                String(localized: "Date", comment: "PDF表格列-日期")
            }
            static var colTime: String {
                String(localized: "Time", comment: "PDF表格列-时间")
            }
            static var colHeartRate: String {
                String(localized: "Heart Rate", comment: "PDF表格列-心率")
            }
            static var colHRV: String {
                String(localized: "RMSSD", comment: "PDF表格列-RMSSD")
            }
            static var colPulseAge: String {
                String(localized: "Vascular Age", comment: "PDF表格列-血管年龄")
            }
            static var colQuality: String {
                String(localized: "Signal", comment: "PDF表格列-信号质量")
            }
        }
    }

    // MARK: - Scanner & Waveform Inspector (Fingertip Only)

    enum Scan {
        static var exitAccessibility: String {
            String(localized: "Close scanner", comment: "扫描页左上角关闭按钮无障碍朗读")
        }
        static var powerOffAccessibility: String {
            String(localized: "Power off monitor", comment: "扫描页右上角电源关闭按钮无障碍朗读")
        }
        static var wideCameraGuideTitle: String {
            String(localized: "Place Fingertip on Rear Wide Camera", comment: "液晶屏未点亮待机态主提示-手指轻覆后置广角镜头")
        }
        static var wideCameraGuideSubtitle: String {
            String(localized: "Cover the wide-angle lens gently and hold steady", comment: "液晶屏未点亮待机态副提示")
        }
        static var standbyPrompt: String {
            String(localized: "Place fingertip gently", comment: "扫描待机引导-轻放指尖")
        }
        static func standbyNextRound(_ reading: Int, _ total: Int) -> String {
            String(localized: "Round \(reading)/\(total) · Place fingertip", comment: "双轮扫描第2轮待机引导")
        }
        static var detectingContact: String {
            String(localized: "Detecting pulse...", comment: "检测到指尖接触")
        }
        static var verifyingPulse: String {
            String(localized: "Verifying pulse...", comment: "正在验证脉搏信号")
        }
        static var settlingSettle: String {
            String(localized: "Rest fingertip · 03", comment: "沉静倒计时第3拍-指尖轻放")
        }
        static var settlingBreathe: String {
            String(localized: "Breathe easy · 02", comment: "沉静倒计时第2拍-自然呼吸")
        }
        static var settlingStill: String {
            String(localized: "Hold still · 01", comment: "沉静倒计时第1拍-保持静止")
        }
        static var holdStill: String {
            String(localized: "Hold still", comment: "信号微弱时简短引导")
        }
        static var touchLighter: String {
            String(localized: "Touch lighter", comment: "按压过重时简短引导")
        }
        static func scanningProgress(_ percent: Int) -> String {
            String(localized: "Scanning · \(percent)%", comment: "扫描进度百分比")
        }
        static func scanningRoundProgress(_ reading: Int, _ total: Int, _ percent: Int) -> String {
            String(localized: "R\(reading)/\(total) · \(percent)%", comment: "双轮扫描进度百分比")
        }
        static var analyzing: String {
            String(localized: "Finalizing...", comment: "扫描结束分析中")
        }
        static var roundSaved: String {
            String(localized: "Round 1 saved · Keep still", comment: "双轮中继提示")
        }
        static var complete: String {
            String(localized: "Scan complete", comment: "扫描完成状态")
        }

        // Waveform Inspector Sheet
        static var waveInspectTitle: String {
            String(localized: "Scan Waveforms", comment: "单次扫描波形检视弹窗标题")
        }
        static var opticalPulseCaption: String {
            String(localized: "Optical fingertip pulse wave", comment: "PPG通道合规标注")
        }
        static var aiECGCaption: String {
            String(localized: "AI-estimated wave · Not a clinical ECG", comment: "AI ECG通道合规标注")
        }
        static var aiABPCaption: String {
            String(localized: "AI-estimated wave · Not a cuff BP reading", comment: "AI ABP通道合规标注")
        }
    }

    // MARK: - Profile & Future Onboarding Fields

    enum Profile {
        static var sectionTitle: String {
            String(localized: "Your Profile", comment: "个人资料分区标题")
        }
        static var birthYear: String {
            String(localized: "Birth Year", comment: "出生年份字段")
        }
        static var age: String {
            String(localized: "Age", comment: "年龄字段")
        }
        static var biologicalSex: String {
            String(localized: "Sex", comment: "性别字段，用于基线参考")
        }
        static var sexFemale: String {
            String(localized: "Female", comment: "性别-女")
        }
        static var sexMale: String {
            String(localized: "Male", comment: "性别-男")
        }
        static var sexOther: String {
            String(localized: "Other", comment: "性别-其他")
        }
        static var sexUnspecified: String {
            String(localized: "Not Set", comment: "性别-未设置")
        }
        static var height: String {
            String(localized: "Height", comment: "身高字段")
        }
        static var weight: String {
            String(localized: "Weight", comment: "体重字段")
        }
        static var measurementUnits: String {
            String(localized: "Units", comment: "单位制选择")
        }
        static var unitsMetric: String {
            String(localized: "Metric (cm, kg)", comment: "公制单位")
        }
        static var unitsImperial: String {
            String(localized: "Imperial (ft, lb)", comment: "英制单位")
        }
        static var activityLevel: String {
            String(localized: "Daily Activity", comment: "日常活动量")
        }
        static var activityLight: String {
            String(localized: "Light", comment: "活动量-轻度")
        }
        static var activityModerate: String {
            String(localized: "Moderate", comment: "活动量-适中")
        }
        static var activityActive: String {
            String(localized: "Active", comment: "活动量-活跃")
        }
        static var wellnessFocus: String {
            String(localized: "Primary Focus", comment: "健康关注目标，供未来向导使用")
        }
        static var focusDailyCheck: String {
            String(localized: "Daily Check", comment: "关注目标-日常自查")
        }
        static var focusRecovery: String {
            String(localized: "Recovery", comment: "关注目标-恢复与压力")
        }
        static var focusPulseAging: String {
            String(localized: "Pulse Wellness", comment: "关注目标-脉搏弹性")
        }
        static var profileFootnote: String {
            String(localized: "Used locally on your iPhone to personalize baseline comparisons.", comment: "个人资料本地隐私说明")
        }
    }

    // MARK: - Settings

    enum Settings {
        static var title: String {
            String(localized: "Settings", comment: "设置页标题")
        }
        static var sectionCamera: String {
            String(localized: "Camera & Sensor", comment: "设置分区-相机与传感器")
        }
        static var sectionScan: String {
            String(localized: "Scan Routine", comment: "设置分区-扫描配置")
        }
        static var sectionHealth: String {
            String(localized: "Apple Health", comment: "设置分区-苹果健康")
        }
        static var sectionPrivacy: String {
            String(localized: "Data & Privacy", comment: "设置分区-数据与隐私")
        }
        static var sectionAbout: String {
            String(localized: "About & Safety", comment: "设置分区-关于与安全说明")
        }
        static var frameRate: String {
            String(localized: "Frame Rate", comment: "相机帧率选项")
        }
        static var fps30: String {
            String(localized: "30 FPS", comment: "30帧每秒")
        }
        static var fps60: String {
            String(localized: "60 FPS", comment: "60帧每秒")
        }
        static var fpsFootnote: String {
            String(localized: "60 FPS is used only when supported by your iPhone camera.", comment: "60帧硬件支持说明")
        }
        static var torchToggle: String {
            String(localized: "Flashlight during scan", comment: "扫描时开启闪光灯开关")
        }
        static var scanRounds: String {
            String(localized: "Scan Rounds", comment: "单轮或双轮扫描设置")
        }
        static var oneRound: String {
            String(localized: "1 Round", comment: "单轮")
        }
        static var twoRounds: String {
            String(localized: "2 Rounds", comment: "双轮")
        }
        static var customDuration: String {
            String(localized: "Custom duration", comment: "自定义每轮时长开关")
        }
        static func durationSeconds(_ sec: Int) -> String {
            String(localized: "\(sec) sec", comment: "秒数显示")
        }
        static var defaultOneRoundNote: String {
            String(localized: "Default: 15 seconds per scan.", comment: "默认单轮时长说明")
        }
        static var defaultTwoRoundsNote: String {
            String(localized: "Default: Round 1 = 20s, Round 2 = 30s.", comment: "默认双轮时长说明")
        }
        static var clearHistoryButton: String {
            String(localized: "Clear Local Scan History", comment: "清除本地历史记录按钮")
        }
        static var clearHistoryConfirmTitle: String {
            String(localized: "Clear all local scans?", comment: "清除本地记录确认弹窗标题")
        }
        static var clearHistoryConfirmBody: String {
            String(localized: "This removes scans stored on this iPhone. Your Apple Health data will not be changed.", comment: "清除本地记录确认说明，强调不影响Apple Health")
        }
        static var versionLabel: String {
            String(localized: "Version", comment: "版本号标签")
        }
    }

    // MARK: - App Store Guideline 1.4.1 Compliance Disclaimers

    enum Compliance {
        static var shortWellnessNote: String {
            String(localized: "For general wellness only · Not medical advice or diagnosis.", comment: "简短合规免责声明")
        }
        static var aiWaveformNote: String {
            String(localized: "AI-estimated from fingertip pulse · Not a clinical ECG or cuff BP monitor.", comment: "AI波形非临床器械声明")
        }
        static var fullFooter: String {
            String(localized: "HeartBeatLens is a general wellness tool, not a medical device. Fingertip optical readings and on-device AI waveform estimates (ECG / ABP) are not clinical ECG recordings, cuff blood-pressure measurements, or diagnoses. Consult a healthcare professional for medical decisions.", comment: "报告页与PDF底部的完整合规免责声明")
        }
        static var healthReadOnlyPrivacyNote: String {
            String(localized: "All pulse processing runs 100% on-device. HeartBeatLens syncs only user-logged vitals and validated optical heart rate with Apple Health, and never writes camera AI-estimated blood pressure.", comment: "端侧隐私与Apple Health双向同步合规声明")
        }
    }

    // MARK: - Single-Scan Paper Checkup Report (Warm Ivory Serrated Scroll)

    enum ScanReport {
        static var reportTitle: String {
            String(localized: "Fingertip Pulse Report", comment: "单次体检长卷主标题")
        }
        static var sampleReportBadge: String {
            String(localized: "DEMO", comment: "空态演示报告印章")
        }
        static var sampleBannerNote: String {
            String(localized: "Demo preview using sample data. Take your first scan to see your own report.", comment: "空态演示报告顶部清晰说明")
        }
        static var demoDataNotice: String {
            String(localized: "scanreport.demo.notice", defaultValue: "Demo data for preview only · Not your real measurement")
        }
        static var startFirstScan: String {
            String(localized: "Start First Scan", comment: "空态示例报告主按钮")
        }
        static var savedStamp: String {
            String(localized: "SAVED", comment: "报告右上角已保存印章")
        }
        static var reportIDPrefix: String {
            String(localized: "ID", comment: "报告编号前缀")
        }
        static var noScanOnDay: String {
            String(localized: "No pulse report recorded on this day.", comment: "周日历所选日期无扫描记录")
        }
        static var latestReportButton: String {
            String(localized: "Latest Report", comment: "跳转至最近一次报告按钮")
        }
        static var shareSavePDF: String {
            String(localized: "Share / Save PDF", comment: "单次体检报告导出矢量PDF按钮")
        }
        static var exportFailedTitle: String {
            String(localized: "Export Failed", comment: "PDF导出失败弹窗标题")
        }
        static var opticalTag: String {
            String(localized: "Optical PPG", comment: "区块标签：光学脉搏")
        }
        static var derivedTag: String {
            String(localized: "Wellness Index", comment: "区块标签：健康指数")
        }

        // Section Headers (00 - 06)
        static var section00Overview: String {
            String(localized: "TODAY'S OVERVIEW", comment: "体检单00：今日总评")
        }
        static var section01HeartWave: String {
            String(localized: "01 · HEART RATE & PULSE WAVE", comment: "体检单01：心率与实测脉搏波")
        }
        static var section02VascularAge: String {
            String(localized: "02 · VASCULAR AGE", comment: "体检单02：血管年龄")
        }
        static var section03RecoveryRhythm: String {
            String(localized: "03 · RECOVERY & RHYTHM", comment: "体检单03：恢复力与节律")
        }
        static var section04AIWaveforms: String {
            String(localized: "04 · AI WAVEFORM PREVIEW", comment: "体检单04：端侧AI波形推演隔离区")
        }
        static var section05InsightsActions: String {
            String(localized: "05 · KEY FINDINGS & NEXT STEPS", comment: "体检单05：今日发现与温和建议")
        }
        static var section06Details: String {
            String(localized: "06 · SCAN DETAILS", comment: "体检单06：测量细节与免责声明")
        }

        // Signal Quality Banner
        static var signalQualityHeader: String {
            String(localized: "SIGNAL QUALITY", comment: "信号质量标题")
        }
        static var qualityGoodNote: String {
            String(localized: "Clear, steady fingertip pulse captured throughout this check.", comment: "信号良好简短说明")
        }
        static var qualityFairNote: String {
            String(localized: "Mild hand movement noted. Suitable for everyday wellness tracking.", comment: "信号一般简短说明")
        }
        static var qualityLowNote: String {
            String(localized: "Signal was weak. Warm your hands and rest fingertip lightly for a clearer check.", comment: "信号较弱简短说明")
        }

        // Executive One-Sentence Summaries (Answers: "How am I today?")
        static var summarySteady: String {
            String(localized: "Your pulse, recovery, and rhythm look calm and steady today.", comment: "今日体检总评-整体平稳")
        }
        static var summaryAttention: String {
            String(localized: "A few readings stand out today. Take a short rest and recheck while seated.", comment: "今日体检总评-值得留意")
        }
        static var summaryWeak: String {
            String(localized: "Pulse contact was light during this scan. Try a calm recheck with warm hands.", comment: "今日体检总评-信号偏弱")
        }
        static var statusAllSteady: String {
            String(localized: "All Steady", comment: "今日总评短标-平稳")
        }
        static var statusWorthNoting: String {
            String(localized: "Worth Noting", comment: "今日总评短标-留意")
        }
        static var statusRecheck: String {
            String(localized: "Recheck", comment: "今日总评短标-建议重测")
        }

        // Section 01: Heart Rate & PPG
        static var personalRangeLabel: String {
            String(localized: "Usual Range", comment: "个人静息心率参考区间")
        }
        static var opticalWaveformLabel: String {
            String(localized: "OPTICAL PPG WAVEFORM", comment: "实测光学脉搏波标题")
        }
        static var opticalWaveformNote: String {
            String(localized: "Measured optically from your fingertip pulse. Not a clinical ECG.", comment: "光学脉搏波合规注释")
        }
        static func sevenDayHRComparison(avgBPM: Int, count: Int) -> String {
            String(localized: "7-Day Avg: \(avgBPM) BPM (\(count) scans)", comment: "7天心率均值对照")
        }

        // Section 02: Vascular Age
        static var zoneResilient: String {
            String(localized: "Resilient", comment: "血管年龄3段尺-左段活力")
        }
        static var zoneBalanced: String {
            String(localized: "Balanced", comment: "血管年龄3段尺-中段均衡")
        }
        static var zoneFirmer: String {
            String(localized: "Firmer", comment: "血管年龄3段尺-右段偏韧")
        }
        static var vascularAgeUnlockTitle: String {
            String(localized: "Building Your Baseline", comment: "未满3次扫描解锁血管年龄标题")
        }

        // Section 03: Recovery & Rhythm
        static var recoveryBalanceLabel: String {
            String(localized: "Recovery Balance", comment: "恢复平衡4格条标题")
        }
        static var recoveryStrong: String {
            String(localized: "Strong", comment: "恢复力4档-充沛")
        }
        static var recoveryGood: String {
            String(localized: "Good", comment: "恢复力4档-良好")
        }
        static var recoveryFair: String {
            String(localized: "Fair", comment: "恢复力4档-一般")
        }
        static var recoveryLow: String {
            String(localized: "Rest", comment: "恢复力4档-需休息")
        }
        static var hrvTargetPrefix: String {
            String(localized: "Target", comment: "HRV目标参考前缀")
        }

        // Section 04: Segregated AI-EST. Waveforms
        static var aiSectionNotice: String {
            String(localized: "On-device AI estimates generated from fingertip pulse. Not a clinical ECG or cuff blood-pressure monitor.", comment: "AI波形隔离区合规说明")
        }
        static var aiPressureRefLabel: String {
            String(localized: "AI Pressure Est.", comment: "AI脉压推演标签")
        }
        static var ecgWaveTitle: String {
            String(localized: "ECG PREVIEW", comment: "AI心电推演波标题")
        }
        static var abpWaveTitle: String {
            String(localized: "ABP PREVIEW", comment: "AI脉压推演波标题")
        }

        // Section 05: Findings & Gentle Actions (Plain 60+ English, Non-Diagnostic)
        static var findingBalancedTitle: String {
            String(localized: "Steady Daily Check", comment: "发现-整体平稳标题")
        }
        static var findingBalancedBody: String {
            String(localized: "Your heart rate and recovery sit comfortably near your personal baseline.", comment: "发现-整体平稳正文")
        }
        static var findingFastPulseTitle: String {
            String(localized: "Faster Pulse Today", comment: "发现-心率偏快标题")
        }
        static var findingFastPulseBody: String {
            String(localized: "Walking, coffee, or tension can raise heart rate temporarily. Rest 5 minutes and check again.", comment: "发现-心率偏快正文")
        }
        static var findingSlowPulseTitle: String {
            String(localized: "Slower Resting Pulse", comment: "发现-心率偏慢标题")
        }
        static var findingSlowPulseBody: String {
            String(localized: "A slower pulse can be normal with fitness or certain medications. Note how you feel.", comment: "发现-心率偏慢正文")
        }
        static var findingLowRecoveryTitle: String {
            String(localized: "Lower Recovery Today", comment: "发现-恢复力偏低标题")
        }
        static var findingLowRecoveryBody: String {
            String(localized: "Your pulse variability is below your usual level. Light pacing and early rest tonight can help.", comment: "发现-恢复力偏低正文")
        }
        static var findingStrongRecoveryTitle: String {
            String(localized: "Strong Recovery Reserve", comment: "发现-恢复力充沛标题")
        }
        static var findingStrongRecoveryBody: String {
            String(localized: "Your pulse variability reflects calm nervous-system balance today.", comment: "发现-恢复力充沛正文")
        }
        static var findingVaryingRhythmTitle: String {
            String(localized: "Rhythm Spacing Varied", comment: "发现-节律波动标题，非心律失常诊断")
        }
        static var findingVaryingRhythmBody: String {
            String(localized: "Slight movement or deep breathing can vary beat spacing. Repeat once while sitting still.", comment: "发现-节律波动正文")
        }

        static var actionBreatheTitle: String {
            String(localized: "2-Minute Slow Breathing", comment: "行动建议-慢呼吸标题")
        }
        static var actionBreatheBody: String {
            String(localized: "Breathe in gently for 4 seconds and out for 6 seconds to settle your pulse.", comment: "行动建议-慢呼吸正文")
        }
        static var actionRoutineTitle: String {
            String(localized: "Check at the Same Time Daily", comment: "行动建议-固定时间测量标题")
        }
        static var actionRoutineBody: String {
            String(localized: "Morning seated checks make weekly patterns much easier to see.", comment: "行动建议-固定时间测量正文")
        }
        static var actionRecheckTitle: String {
            String(localized: "Try a Calm Recheck", comment: "行动建议-弱信号重测标题")
        }
        static var actionRecheckBody: String {
            String(localized: "Warm your fingers, rest your hand on a table, and touch the lens lightly.", comment: "行动建议-弱信号重测正文")
        }
        static var actionRestTitle: String {
            String(localized: "Prioritize Easy Rest Tonight", comment: "行动建议-今晚早睡恢复标题")
        }
        static var actionRestBody: String {
            String(localized: "Aim for a calm evening, steady hydration, and a consistent bedtime.", comment: "行动建议-今晚早睡恢复正文")
        }

        // Section 06: Details & Authoritative Sources
        static var detailMethod: String {
            String(localized: "Method", comment: "扫描细节-采集方式")
        }
        static var detailMethodValue: String {
            String(localized: "Rear Camera Optical PPG", comment: "扫描细节-后置镜头光学PPG")
        }
        static var detailWaveform: String {
            String(localized: "Waveform", comment: "扫描细节-波形窗")
        }
        static func waveformMeta(samples: Int, rateHz: Int) -> String {
            String(localized: "\(samples) pts · \(rateHz) Hz", comment: "波形采样点数与频率")
        }
        static var footerStamp: String {
            String(localized: "WELLNESS REFERENCE ONLY · NOT A MEDICAL DEVICE", comment: "纸质体检单页脚印章")
        }
        static func sourcePrefix(_ org: String) -> String {
            String(localized: "Reference: \(org)", comment: "权威健康参考来源前缀")
        }
        static var refAHAHeartRate: String {
            String(localized: "American Heart Association – Target Heart Rates", comment: "权威参考-AHA心率")
        }
        static var refHarvardHRV: String {
            String(localized: "Harvard Health – Heart Rate Variability", comment: "权威参考-哈佛HRV")
        }
        static var refAHAHealthyLiving: String {
            String(localized: "American Heart Association – Life's Essential 8", comment: "权威参考-AHA心血管健康生活")
        }

        // Non-VIP 01-06 Blurred Report Lock Overlay (6 Concise, Instant-Read Items)
        enum ProLock {
            static var title: String {
                String(localized: "scanreport.lock.title", defaultValue: "Unlock Full Pulse Report")
            }
            static var ctaUnlock: String {
                String(localized: "scanreport.lock.cta", defaultValue: "Unlock Pro Report")
            }

            static var item01Title: String {
                String(localized: "scanreport.lock.01.title", defaultValue: "01 · Pulse & PPG Wave")
            }
            static var item01Desc: String {
                String(localized: "scanreport.lock.01.desc", defaultValue: "Heart rate & live optical wave")
            }
            static var item02Title: String {
                String(localized: "scanreport.lock.02.title", defaultValue: "02 · Vascular Age")
            }
            static var item02Desc: String {
                String(localized: "scanreport.lock.02.desc", defaultValue: "Arterial wellness vs. your age")
            }
            static var item03Title: String {
                String(localized: "scanreport.lock.03.title", defaultValue: "03 · Recovery & Rhythm")
            }
            static var item03Desc: String {
                String(localized: "scanreport.lock.03.desc", defaultValue: "Daily HRV & beat steadiness")
            }
            static var item04Title: String {
                String(localized: "scanreport.lock.04.title", defaultValue: "04 · AI ECG & ABP")
            }
            static var item04Desc: String {
                String(localized: "scanreport.lock.04.desc", defaultValue: "On-device waveform preview")
            }
            static var item05Title: String {
                String(localized: "scanreport.lock.05.title", defaultValue: "05 · Action Plan")
            }
            static var item05Desc: String {
                String(localized: "scanreport.lock.05.desc", defaultValue: "Key findings & daily next steps")
            }
            static var item06Title: String {
                String(localized: "scanreport.lock.06.title", defaultValue: "06 · Doctor PDF")
            }
            static var item06Desc: String {
                String(localized: "scanreport.lock.06.desc", defaultValue: "Full scan details & PDF export")
            }
        }

    }


    // MARK: - Simplified Trends Verdict ("How have I been lately?")

    enum TrendsVerdict {
        static func steadyOverDays(_ days: Int) -> String {
            String(localized: "Steady over \(days) days", comment: "趋势大字结论-近N天整体平稳")
        }
        static func higherOverDays(_ days: Int) -> String {
            String(localized: "Trending higher (\(days)D)", comment: "趋势大字结论-近N天偏高")
        }
        static func lowerOverDays(_ days: Int) -> String {
            String(localized: "Trending lower (\(days)D)", comment: "趋势大字结论-近N天偏低")
        }
        static func improvingOverDays(_ days: Int) -> String {
            String(localized: "Improving over \(days) days", comment: "趋势大字结论-近N天向好")
        }
        static var gettingStartedTitle: String {
            String(localized: "Getting started", comment: "趋势大字结论-样本不足刚起步")
        }
        static var steadyHRNote: String {
            String(localized: "Your heart rate stayed close to your usual level.", comment: "趋势副标题-心率平稳")
        }
        static var higherHRNote: String {
            String(localized: "Recent checks ran a little faster than earlier.", comment: "趋势副标题-心率略快")
        }
        static var lowerHRNote: String {
            String(localized: "Recent checks ran calmer than earlier.", comment: "趋势副标题-心率更平缓")
        }
        static var steadyRecoveryNote: String {
            String(localized: "Your daily recovery stayed well balanced.", comment: "趋势副标题-恢复力平稳")
        }
        static var higherRecoveryNote: String {
            String(localized: "Your recovery has strengthened in recent checks.", comment: "趋势副标题-恢复力上升")
        }
        static var lowerRecoveryNote: String {
            String(localized: "Recent recovery dipped slightly. Extra rest helps.", comment: "趋势副标题-恢复力略降")
        }
        static var steadyAgeNote: String {
            String(localized: "Your vascular age stayed steady across checks.", comment: "趋势副标题-血管年龄平稳")
        }
        static var higherAgeNote: String {
            String(localized: "Recent estimates ran slightly firmer than earlier.", comment: "趋势副标题-血管年龄略偏韧")
        }
        static var lowerAgeNote: String {
            String(localized: "Recent pulse estimates look more resilient.", comment: "趋势副标题-血管年龄更年轻")
        }
        static var steadyPressureNote: String {
            String(localized: "AI pressure estimates stayed steady across checks.", comment: "趋势副标题-AI脉压平稳")
        }
        static var higherPressureNote: String {
            String(localized: "Recent AI estimates ran higher. Confirm with a cuff.", comment: "趋势副标题-AI脉压略升并提示袖带确认")
        }
        static var lowerPressureNote: String {
            String(localized: "Recent AI estimates trended slightly lower.", comment: "趋势副标题-AI脉压略降")
        }
        static var needMoreScansNote: String {
            String(localized: "Save a few scans on different days to see your pattern.", comment: "趋势副标题-数据不足引导")
        }
        static var tapRowHint: String {
            String(localized: "Tap any scan to open its full report", comment: "扫描日志点击打开完整体检长卷提示")
        }
    }

    // MARK: - Simplified Insight Action Guide ("What should I do?")

    enum ActionGuide {
        static var pageSubtitle: String {
            String(localized: "Simple daily steps based on your scans", comment: "洞察页极简副标题")
        }
        static var topFocusHeader: String {
            String(localized: "TODAY'S FOCUS", comment: "洞察顶部唯一重点行动卡标签")
        }
        static var nextStepsHeader: String {
            String(localized: "NEXT STEPS", comment: "洞察下方2-3条行动建议区标题")
        }
        static var emptyTitle: String {
            String(localized: "Take your first fingertip check", comment: "洞察空态主行动标题")
        }
        static var emptyReason: String {
            String(localized: "One calm 15-second scan unlocks personalized daily guidance.", comment: "洞察空态说明")
        }

        // Action 1: Early Rest / Recovery Dip
        static var restEarlyTitle: String {
            String(localized: "Rest early tonight", comment: "行动-今晚早睡恢复")
        }
        static var restEarlyReasonHRV: String {
            String(localized: "Your recovery dipped below your recent average.", comment: "原因-HRV低于近期均值")
        }
        static func restEarlyReasonSleep(_ hoursText: String) -> String {
            String(localized: "Last sleep was \(hoursText) hrs in Apple Health.", comment: "原因-Apple Health主睡眠偏短")
        }

        // Action 2: Slow Breathing / Faster Pulse
        static var slowBreathingTitle: String {
            String(localized: "Take 2 minutes to breathe slowly", comment: "行动-2分钟慢呼吸")
        }
        static var slowBreathingReason: String {
            String(localized: "Your recent heart rate ran slightly above your usual pace.", comment: "原因-心率高于个人常态")
        }

        // Action 3: Calm Seated Recheck / Varying Rhythm or Weak Signal
        static var seatedRecheckTitle: String {
            String(localized: "Recheck while seated and still", comment: "行动-静坐复测")
        }
        static var seatedRecheckReason: String {
            String(localized: "Beat spacing varied slightly on your last check. Rest 5 minutes first.", comment: "原因-上次节律有轻度波动")
        }

        // Action 4: Gentle Daily Walk / Activity
        static var easyWalkTitle: String {
            String(localized: "Take an easy 20-minute walk", comment: "行动-轻松散步20分钟")
        }
        static func easyWalkReasonSteps(_ stepsText: String) -> String {
            String(localized: "You've logged \(stepsText) steps today. Light movement supports circulation.", comment: "原因-今日步数偏少")
        }
        static var easyWalkReasonElasticity: String {
            String(localized: "Regular light walking helps support healthy pulse elasticity.", comment: "原因-温和步行有助于维持脉搏弹性")
        }

        // Action 5: Consistent Morning Check
        static var morningCheckTitle: String {
            String(localized: "Check each morning around the same time", comment: "行动-每天早上固定时间自查")
        }
        static var morningCheckReason: String {
            String(localized: "Checking at a calm, consistent hour makes weekly shifts easy to spot.", comment: "原因-固定晨检便于发现真实变化")
        }
        static func unlockAgeReason(_ remaining: Int) -> String {
            remaining == 1
                ? String(localized: "1 more calm scan unlocks your vascular age baseline.", comment: "原因-还差1次解锁血管年龄")
                : String(localized: "\(remaining) more calm scans unlock your vascular age baseline.", comment: "原因-还差多次解锁血管年龄")
        }

        // Action 6: Keep Steady Routine (Positive reinforcement)
        static var keepRoutineTitle: String {
            String(localized: "Keep up your steady routine", comment: "行动-保持当前好习惯")
        }
        static var keepRoutineReason: String {
            String(localized: "Your pulse and recovery are right in line with your usual baseline.", comment: "原因-心率与恢复力处于平稳基线")
        }

        // Action 7: Share Doctor Report
        static var shareDoctorTitle: String {
            String(localized: "Bring your summary to your next visit", comment: "行动-复诊带给医生看")
        }
        static var shareDoctorReason: String {
            String(localized: "You have enough recent checks to export a clean PDF in Report.", comment: "原因-已有足够记录可导出PDF")
        }

        // Action 8: Hydration & Evening Wind-Down
        static var eveningWindDownTitle: String {
            String(localized: "Keep evenings calm and hydrated", comment: "行动-晚间放松与补水")
        }
        static var eveningWindDownReason: String {
            String(localized: "Evening checks ran slightly higher than mornings. A quiet routine helps.", comment: "原因-晚间心率略高于早间")
        }

        // Quiet Apple Health Context Strip
        static var healthConnectedFooter: String {
            String(localized: "Includes read-only sleep, steps & resting HR from Apple Health.", comment: "底部已接入Apple Health提示")
        }
        static var healthConnectPrompt: String {
            String(localized: "Add sleep & steps from Apple Health for smarter daily steps.", comment: "未连接Apple Health时的温和提示")
        }
    }

    // MARK: - Home Thermal Slip & Summary Labels (Cleaned in Stage 4)

    enum BodyHome {
        static var readyStatus: String {
            String(localized: "Ready", comment: "首页无扫描时的待机状态词")
        }
        static var avgLabel: String {
            String(localized: "AVG", comment: "趋势3格汇总-均值")
        }
        static var lowLabel: String {
            String(localized: "LOW", comment: "趋势3格汇总-最低")
        }
        static var highLabel: String {
            String(localized: "HIGH", comment: "趋势3格汇总-最高")
        }
        static var scanButton: String {
            String(localized: "Scan", comment: "轻量扫描按钮")
        }
        static var previewReport: String {
            String(localized: "Preview Report", comment: "首页空态锯齿纸单预览示例报告入口")
        }
        static var fullReportPill: String {
            String(localized: "Full Report", comment: "首页报告纸单打开完整报告按钮")
        }
    }

    // MARK: - Hardware Dock, Compact Units & Core Tab UI

    // MARK: 5-Slot Hardware Dock

    enum HardwareDock {
        static var home: String {
            String(localized: "dock.home", defaultValue: "Home")
        }
        static var coach: String {
            String(localized: "dock.coach", defaultValue: "Coach")
        }
        static var measure: String {
            String(localized: "dock.measure", defaultValue: "Measure")
        }
        static var care: String {
            String(localized: "dock.care", defaultValue: "Care")
        }
        static var report: String {
            String(localized: "dock.report", defaultValue: "Report")
        }
    }

    // MARK: Compact Clinical Units & Status Micro-Labels

    enum VitalsShort {
        static var bpm: String {
            String(localized: "vitals.unit.bpm", defaultValue: "BPM")
        }
        static var mmHg: String {
            String(localized: "vitals.unit.mmhg", defaultValue: "mmHg")
        }
        static var kPa: String {
            String(localized: "vitals.unit.kpa", defaultValue: "kPa")
        }
        static var mgdL: String {
            String(localized: "vitals.unit.mgdl", defaultValue: "mg/dL")
        }
        static var mmolL: String {
            String(localized: "vitals.unit.mmoll", defaultValue: "mmol/L")
        }
        static var percent: String {
            String(localized: "vitals.unit.percent", defaultValue: "%")
        }
        static var ms: String {
            String(localized: "vitals.unit.ms", defaultValue: "ms")
        }
        static var yrs: String {
            String(localized: "vitals.unit.yrs", defaultValue: "yrs")
        }

        static var hr: String {
            String(localized: "vitals.short.hr", defaultValue: "HR")
        }
        static var bp: String {
            String(localized: "vitals.short.bp", defaultValue: "BP")
        }
        static var glucose: String {
            String(localized: "vitals.short.glu", defaultValue: "GLU")
        }
        static var spo2: String {
            String(localized: "vitals.short.spo2", defaultValue: "SpO₂")
        }
        static var hrv: String {
            String(localized: "vitals.short.hrv", defaultValue: "HRV")
        }
        static var vascular: String {
            String(localized: "vitals.short.vascular", defaultValue: "AGE")
        }

        static var sys: String {
            String(localized: "vitals.short.sys", defaultValue: "SYS")
        }
        static var dia: String {
            String(localized: "vitals.short.dia", defaultValue: "DIA")
        }
        static var pulse: String {
            String(localized: "vitals.short.pulse", defaultValue: "PULSE")
        }

        static var steady: String {
            String(localized: "vitals.status.steady", defaultValue: "Steady")
        }
        static var notice: String {
            String(localized: "vitals.status.notice", defaultValue: "Notice")
        }
        static var normal: String {
            String(localized: "vitals.status.normal", defaultValue: "Normal")
        }
        static var on: String {
            String(localized: "hardware.switch.on", defaultValue: "ON")
        }
        static var off: String {
            String(localized: "hardware.switch.off", defaultValue: "OFF")
        }

        static var range7D: String {
            String(localized: "range.7d", defaultValue: "7D")
        }
        static var range30D: String {
            String(localized: "range.30d", defaultValue: "30D")
        }
        static var range90D: String {
            String(localized: "range.90d", defaultValue: "90D")
        }
    }

    // MARK: Measure Instrument Sheet (BP / Glucose / SpO2 + Camera Pulse Scan)

    enum MeasureUI {
        static var title: String {
            String(localized: "measure.title", defaultValue: "Record Vitals")
        }
        static var bloodPressure: String {
            String(localized: "measure.tab.bp", defaultValue: "Blood Pressure")
        }
        static var glucose: String {
            String(localized: "measure.tab.glucose", defaultValue: "Glucose")
        }
        static var bloodOxygen: String {
            String(localized: "measure.tab.spo2", defaultValue: "SpO₂")
        }
        static var saveReading: String {
            String(localized: "measure.action.save", defaultValue: "Save Reading")
        }
        static var readingSaved: String {
            String(localized: "measure.action.saved", defaultValue: "Saved")
        }
        static var cameraPulseScan: String {
            String(localized: "measure.action.camera_pulse", defaultValue: "Camera Pulse Scan")
        }
        static var undo: String {
            String(localized: "measure.action.undo", defaultValue: "Undo")
        }
        static var closeAccessibility: String {
            String(localized: "measure.a11y.close", defaultValue: "Close")
        }
    }

    // MARK: Coach Tab (Merged Bio-Specimens + Trends)

    enum CoachUI {
        static var title: String {
            String(localized: "coach.title", defaultValue: "Coach")
        }
        static var recovery: String {
            String(localized: "coach.specimen.recovery", defaultValue: "RECOVERY")
        }
        static var vascular: String {
            String(localized: "coach.specimen.vascular", defaultValue: "VASCULAR")
        }
        static var breathe: String {
            String(localized: "coach.pod.breathe", defaultValue: "Breathe")
        }
        static var sleep: String {
            String(localized: "coach.pod.sleep", defaultValue: "Sleep")
        }
        static var walk: String {
            String(localized: "coach.pod.walk", defaultValue: "Walk")
        }
        static func vascularPedestalLabel(ageYears: Int, deltaYears: Int) -> String {
            if deltaYears < 0 {
                return "\(ageYears) \(VitalsShort.yrs) ▼\(abs(deltaYears))"
            } else if deltaYears > 0 {
                return "\(ageYears) \(VitalsShort.yrs) ▲\(deltaYears)"
            } else {
                return "\(ageYears) \(VitalsShort.yrs)"
            }
        }
        static func scansRemaining(_ count: Int) -> String {
            String(localized: "coach.unlock.remaining", defaultValue: "\(count)/3")
        }
        static func inhaleSec(_ seconds: Int) -> String {
            String(localized: "coach.breathe.inhale_sec", defaultValue: "Inhale slowly · \(seconds)s")
        }
        static func exhaleSec(_ seconds: Int) -> String {
            String(localized: "coach.breathe.exhale_sec", defaultValue: "Exhale gently · \(seconds)s")
        }
    }

    // MARK: Care Tab (Tactile Pillbox + Measurement Alarms)

    enum CareUI {
        static var title: String {
            String(localized: "care.title", defaultValue: "Care")
        }
        static var morning: String {
            String(localized: "care.slot.morning", defaultValue: "Morning")
        }
        static var evening: String {
            String(localized: "care.slot.evening", defaultValue: "Evening")
        }
        static var taken: String {
            String(localized: "care.dose.taken", defaultValue: "Taken")
        }
        static var take: String {
            String(localized: "care.dose.take", defaultValue: "Take")
        }
        static var allDone: String {
            String(localized: "care.status.all_done", defaultValue: "Done")
        }
        static var addAccessibility: String {
            String(localized: "care.a11y.add", defaultValue: "Add Reminder or Medication")
        }
    }

    // MARK: Report Tab (Medical Clipboard + Paper Slips)

    enum ReportV2 {
        static var title: String {
            String(localized: "report.v2.title", defaultValue: "Report")
        }
        static var pdf: String {
            String(localized: "report.v2.action.pdf", defaultValue: "PDF")
        }
        static var share: String {
            String(localized: "report.v2.action.share", defaultValue: "Share")
        }
        static var print: String {
            String(localized: "report.v2.action.print", defaultValue: "Print")
        }
        static var reportPill: String {
            String(localized: "report.v2.home.pill", defaultValue: "Report")
        }
        static var calendarAccessibility: String {
            String(localized: "report.v2.a11y.calendar", defaultValue: "History Calendar")
        }
        static var cardio: String {
            String(localized: "report.v2.tab.cardio", defaultValue: "Cardio")
        }
        static var vitals: String {
            String(localized: "report.v2.tab.vitals", defaultValue: "Vitals")
        }
        static var meds: String {
            String(localized: "report.v2.tab.meds", defaultValue: "Meds")
        }
        static var emptyHint: String {
            String(localized: "report.empty_hint", defaultValue: "Complete a check to unlock your doctor PDF")
        }
    }

    // MARK: - Clinical Vitals, Safety Alerts & Care Engine

    // MARK: - Vitals Data Sources & Labels

    enum VitalsCare {
        static var bloodPressure: String {
            String(localized: "vitals.bp.name", defaultValue: "Blood Pressure")
        }
        static var bloodGlucose: String {
            String(localized: "vitals.glucose.name", defaultValue: "Blood Glucose")
        }
        static var bloodOxygen: String {
            String(localized: "vitals.oxygen.name", defaultValue: "Blood Oxygen")
        }
        static var systolic: String {
            String(localized: "vitals.bp.systolic", defaultValue: "Systolic")
        }
        static var diastolic: String {
            String(localized: "vitals.bp.diastolic", defaultValue: "Diastolic")
        }
        static var pulse: String {
            String(localized: "vitals.pulse", defaultValue: "Pulse")
        }

        // Source badges (strict App Store compliance segregation)
        static var sourceOpticalPPG: String {
            String(localized: "vitals.source.optical", defaultValue: "Optical PPG")
        }
        static var sourceManualCuff: String {
            String(localized: "vitals.source.cuff", defaultValue: "Manual Cuff")
        }
        static var sourceManualMeter: String {
            String(localized: "vitals.source.meter", defaultValue: "Manual Meter")
        }
        static var sourceManualOximeter: String {
            String(localized: "vitals.source.oximeter", defaultValue: "Manual Oximeter")
        }
        static var sourceAppleHealth: String {
            String(localized: "vitals.source.health", defaultValue: "Apple Health")
        }

        // Timestamp helpers
        static func todayAt(_ time: String) -> String {
            String(localized: "vitals.time.today_at", defaultValue: "Today · \(time)")
        }
        static func dateAndTime(_ date: String, _ time: String) -> String {
            String(localized: "vitals.time.date_time", defaultValue: "\(date) · \(time)")
        }

        // AHA Blood Pressure Categories (short, clear for 60+)
        static var bpLow: String {
            String(localized: "vitals.bp.cat.low", defaultValue: "Low")
        }
        static var bpNormal: String {
            String(localized: "vitals.bp.cat.normal", defaultValue: "Normal")
        }
        static var bpElevated: String {
            String(localized: "vitals.bp.cat.elevated", defaultValue: "Elevated")
        }
        static var bpStage1: String {
            String(localized: "vitals.bp.cat.stage1", defaultValue: "High · S1")
        }
        static var bpStage2: String {
            String(localized: "vitals.bp.cat.stage2", defaultValue: "High · S2")
        }
        static var bpCrisis: String {
            String(localized: "vitals.bp.cat.crisis", defaultValue: "Very High")
        }
        static var bpInvalidBadge: String {
            String(localized: "vitals.bp.invalid.badge", defaultValue: "Check")
        }
        static var bpInvalidAlert: String {
            String(localized: "vitals.bp.invalid.alert", defaultValue: "Systolic must be higher than diastolic.")
        }

        // Glucose Meal Contexts
        static var ctxFasting: String {
            String(localized: "vitals.glu.ctx.fasting", defaultValue: "Fasting")
        }
        static var ctxBeforeMeal: String {
            String(localized: "vitals.glu.ctx.before_meal", defaultValue: "Before Meal")
        }
        static var ctxAfterMeal: String {
            String(localized: "vitals.glu.ctx.after_meal", defaultValue: "After Meal")
        }
        static var ctxBedtime: String {
            String(localized: "vitals.glu.ctx.bedtime", defaultValue: "Bedtime")
        }
        static var ctxGeneral: String {
            String(localized: "vitals.glu.ctx.general", defaultValue: "Anytime")
        }

        // ADA Glucose Categories
        static var glucoseUrgentLow: String {
            String(localized: "vitals.glu.cat.urgent_low", defaultValue: "Urgent Low")
        }
        static var glucoseLow: String {
            String(localized: "vitals.glu.cat.low", defaultValue: "Low")
        }
        static var glucoseNormal: String {
            String(localized: "vitals.glu.cat.normal", defaultValue: "In Range")
        }
        static var glucoseElevated: String {
            String(localized: "vitals.glu.cat.elevated", defaultValue: "Above Range")
        }
        static var glucoseHigh: String {
            String(localized: "vitals.glu.cat.high", defaultValue: "High")
        }
        static var glucoseTargetPreprandial: String {
            String(localized: "vitals.glu.target.pre", defaultValue: "Pre-meal target")
        }
        static var glucoseTargetPostprandial: String {
            String(localized: "vitals.glu.target.post", defaultValue: "After-meal target")
        }

        // SpO2 Categories
        static var spo2Normal: String {
            String(localized: "vitals.spo2.cat.normal", defaultValue: "Normal")
        }
        static var spo2Lower: String {
            String(localized: "vitals.spo2.cat.lower", defaultValue: "Lower")
        }
        static var spo2UrgentLow: String {
            String(localized: "vitals.spo2.cat.urgent_low", defaultValue: "Low SpO₂")
        }
    }

    // MARK: - Clinical Safety Thresholds (Non-Diagnostic Guidance)

    enum SafetyAlerts {
        static var saveAnyway: String {
            String(localized: "safety.action.save_anyway", defaultValue: "Save Reading Anyway")
        }
        static var recheckNow: String {
            String(localized: "safety.action.recheck", defaultValue: "Recheck Reading")
        }

        // High BP >= 180/120
        static var bpHighTitle: String {
            String(localized: "safety.bp.title", defaultValue: "Very High Blood Pressure")
        }
        static var bpHighAction: String {
            String(localized: "safety.bp.action", defaultValue: "Sit quietly for 5 minutes and check again with your cuff.")
        }
        static var bpHighEmergency: String {
            String(localized: "safety.bp.emergency", defaultValue: "If you have chest pain, shortness of breath, numbness, or vision changes, seek medical care right away.")
        }

        // Glucose ADA Alerts
        static var glucoseUrgentLowTitle: String {
            String(localized: "safety.glu.urgent_low.title", defaultValue: "Urgent Low Glucose")
        }
        static var glucoseUrgentLowAction: String {
            String(localized: "safety.glu.urgent_low.action", defaultValue: "Take fast-acting carbs right away and recheck in 15 minutes.")
        }
        static var glucoseUrgentLowEmergency: String {
            String(localized: "safety.glu.urgent_low.emergency", defaultValue: "If you feel confused, dizzy, or unable to swallow safely, get emergency help immediately.")
        }
        static var glucoseLowTitle: String {
            String(localized: "safety.glu.low.title", defaultValue: "Low Blood Glucose")
        }
        static var glucoseLowAction: String {
            String(localized: "safety.glu.low.action", defaultValue: "Consider 15g fast-acting carbs and recheck in 15 minutes.")
        }
        static var glucoseLowGuidance: String {
            String(localized: "safety.glu.low.guidance", defaultValue: "Confirm with your meter if symptoms do not match this number.")
        }
        static var glucoseVeryHighTitle: String {
            String(localized: "safety.glu.high.title", defaultValue: "Very High Glucose")
        }
        static var glucoseVeryHighAction: String {
            String(localized: "safety.glu.high.action", defaultValue: "Wash hands, recheck with your meter, and stay hydrated.")
        }
        static var glucoseVeryHighEmergency: String {
            String(localized: "safety.glu.high.emergency", defaultValue: "Contact your doctor promptly—especially if you feel nauseous, short of breath, or unwell.")
        }

        // Low SpO2 < 90%
        static var spo2LowTitle: String {
            String(localized: "safety.spo2.title", defaultValue: "Low Blood Oxygen")
        }
        static var spo2LowRecheck: String {
            String(localized: "safety.spo2.recheck", defaultValue: "Warm your fingers, sit upright, and recheck with your pulse oximeter.")
        }
        static var spo2LowEmergency: String {
            String(localized: "safety.spo2.emergency", defaultValue: "If SpO₂ stays below 90% or you feel short of breath, seek prompt medical care.")
        }
    }

    // MARK: - Dose Units, Medications & Reminders

    enum CareEngine {
        // Dose units
        static var unitMg: String {
            String(localized: "care.unit.mg", defaultValue: "mg")
        }
        static var unitMcg: String {
            String(localized: "care.unit.mcg", defaultValue: "mcg")
        }
        static var unitMl: String {
            String(localized: "care.unit.ml", defaultValue: "mL")
        }
        static var unitTablet: String {
            String(localized: "care.unit.tablet", defaultValue: "tablet")
        }
        static var unitTablets: String {
            String(localized: "care.unit.tablets", defaultValue: "tablets")
        }

        static func tabletLabel(for normalizedAmount: String) -> String {
            let cleaned = normalizedAmount
                .replacingOccurrences(of: ",", with: ".")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let value = Double(cleaned), abs(value - 1.0) < 0.001 {
                return unitTablet
            }
            return unitTablets
        }

        // Schedule summaries
        static var dailyLabel: String {
            String(localized: "care.schedule.daily", defaultValue: "Daily")
        }
        static var ongoingLabel: String {
            String(localized: "care.schedule.ongoing", defaultValue: "Ongoing")
        }
        static func timesDailySummary(_ count: Int, times: String) -> String {
            String(localized: "care.schedule.times_daily", defaultValue: "\(count)× · \(times)")
        }

        // Built-in reminder slot titles
        static var morningCheckTitle: String {
            String(localized: "care.alarm.morning.title", defaultValue: "Morning Check")
        }
        static var eveningCheckTitle: String {
            String(localized: "care.alarm.evening.title", defaultValue: "Evening Check")
        }
        static var wakeUpCheckTitle: String {
            String(localized: "care.alarm.wakeup.title", defaultValue: "Wake-Up Check")
        }
        static var presetBPCheck: String {
            String(localized: "care.alarm.preset.bp", defaultValue: "Blood Pressure")
        }
        static var presetGlucoseCheck: String {
            String(localized: "care.alarm.preset.glucose", defaultValue: "Glucose Check")
        }
        static var presetSpO2Check: String {
            String(localized: "care.alarm.preset.spo2", defaultValue: "SpO₂ Check")
        }

        // Notification titles, bodies & lock-screen actions
        static var bpNotifBody: String {
            String(localized: "care.notif.bp.body", defaultValue: "Time to record your blood pressure reading.")
        }
        static var glucoseNotifBody: String {
            String(localized: "care.notif.glucose.body", defaultValue: "Time to record your blood glucose reading.")
        }
        static var oxygenNotifBody: String {
            String(localized: "care.notif.spo2.body", defaultValue: "Time to record your blood oxygen reading.")
        }
        static func medNotifTitle(_ name: String, dose: String) -> String {
            String(localized: "care.notif.med.title", defaultValue: "\(name) · \(dose)")
        }
        static var medNotifBody: String {
            String(localized: "care.notif.med.body", defaultValue: "Time for your scheduled medication.")
        }
        static var markTakenAction: String {
            String(localized: "care.notif.action.taken", defaultValue: "Mark Taken")
        }
        static var snooze15MinAction: String {
            String(localized: "care.notif.action.snooze15", defaultValue: "Snooze 15 min")
        }
    }

    // MARK: - Care Pillbox & Alarm Editors

    enum CarePhase9 {
        // Quick-add menu & section labels
        static var addMedication: String {
            String(localized: "care.p9.add_medication", defaultValue: "Add Medication")
        }
        static var editMedication: String {
            String(localized: "care.p9.edit_medication", defaultValue: "Edit Medication")
        }
        static var addAlarm: String {
            String(localized: "care.p9.add_alarm", defaultValue: "Add Check Alarm")
        }
        static var editAlarm: String {
            String(localized: "care.p9.edit_alarm", defaultValue: "Edit Alarm")
        }
        static var editShort: String {
            String(localized: "care.p9.edit", defaultValue: "Edit")
        }
        static var previewBadge: String {
            String(localized: "care.p9.preview", defaultValue: "Preview")
        }
        static var pausedBadge: String {
            String(localized: "care.p9.paused", defaultValue: "Paused")
        }
        static var offDayBadge: String {
            String(localized: "care.p9.off_day", defaultValue: "Off Today")
        }

        // Dose actions & states
        static var statusDue: String {
            String(localized: "care.p9.status.due", defaultValue: "Due")
        }
        static var statusUpcoming: String {
            String(localized: "care.p9.status.upcoming", defaultValue: "Next")
        }
        static var statusTaken: String {
            String(localized: "care.p9.status.taken", defaultValue: "Taken")
        }
        static var statusSkipped: String {
            String(localized: "care.p9.status.skipped", defaultValue: "Skipped")
        }
        static var actionSkipDose: String {
            String(localized: "care.p9.action.skip", defaultValue: "Skip Dose")
        }
        static var actionUndo: String {
            String(localized: "care.p9.action.undo", defaultValue: "Undo")
        }

        // Permission banner
        static var notificationsOffTitle: String {
            String(localized: "care.p9.notif_off", defaultValue: "Alerts Paused")
        }
        static var enableShort: String {
            String(localized: "care.p9.enable", defaultValue: "Enable")
        }

        // Medication Editor
        static var drugName: String {
            String(localized: "care.p9.med.name", defaultValue: "Medication")
        }
        static var drugNamePlaceholder: String {
            String(localized: "care.p9.med.placeholder", defaultValue: "e.g. Amlodipine")
        }
        static var appearanceLabel: String {
            String(localized: "care.p9.med.appearance", defaultValue: "Shape & Color")
        }
        static var doseLabel: String {
            String(localized: "care.p9.med.dose", defaultValue: "Dose")
        }
        static var timesPerDay: String {
            String(localized: "care.p9.med.times_per_day", defaultValue: "Times per Day")
        }
        static var repeatDays: String {
            String(localized: "care.p9.med.repeat", defaultValue: "Repeat")
        }
        static var startDate: String {
            String(localized: "care.p9.med.start_date", defaultValue: "Start")
        }
        static var endDate: String {
            String(localized: "care.p9.med.end_date", defaultValue: "End")
        }
        static var activeToggle: String {
            String(localized: "care.p9.med.active", defaultValue: "Active")
        }
        static var saveMedication: String {
            String(localized: "care.p9.med.save", defaultValue: "Save Medication")
        }
        static var deleteMedication: String {
            String(localized: "care.p9.med.delete", defaultValue: "Delete Medication")
        }
        static var deleteMedicationConfirmTitle: String {
            String(localized: "care.p9.med.delete_title", defaultValue: "Delete this medication?")
        }
        static var deleteMedicationConfirmBody: String {
            String(localized: "care.p9.med.delete_body", defaultValue: "All scheduled reminders for this medication will be cancelled immediately.")
        }

        // Alarm Editor
        static var metricLabel: String {
            String(localized: "care.p9.alarm.metric", defaultValue: "Vital Check")
        }
        static var alarmLabel: String {
            String(localized: "care.p9.alarm.label", defaultValue: "Label")
        }
        static var alarmTimeLabel: String {
            String(localized: "care.p9.alarm.time", defaultValue: "Time")
        }
        static var saveAlarm: String {
            String(localized: "care.p9.alarm.save", defaultValue: "Save Alarm")
        }
        static var deleteAlarm: String {
            String(localized: "care.p9.alarm.delete", defaultValue: "Delete Alarm")
        }
        static var deleteAlarmConfirmTitle: String {
            String(localized: "care.p9.alarm.delete_title", defaultValue: "Delete this alarm?")
        }
        static var deleteAlarmConfirmBody: String {
            String(localized: "care.p9.alarm.delete_body", defaultValue: "This check reminder will stop ringing immediately.")
        }

        // Settings Glucose Unit & Local Vitals Summary
        static var glucoseUnitTitle: String {
            String(localized: "settings.p9.glucose_unit", defaultValue: "Glucose Unit")
        }
        static func manualVitalsCount(_ count: Int) -> String {
            count == 1
                ? String(localized: "settings.p9.vitals_count_one", defaultValue: "1 manual vital")
                : String(localized: "settings.p9.vitals_count_many", defaultValue: "\(count) manual vitals")
        }
    }

    // MARK: - Doctor PDF & Multi-Vital Checkup Report

    enum ReportPhase10 {
        // Daily Paper Report (Calendar-Equipped Sheet)
        static var dailyManualVitalsSection: String {
            String(localized: "report.p10.daily_manual_vitals", defaultValue: "HOME VITALS LOGGED THIS DAY")
        }
        static var dailyVitalsTitle: String {
            String(localized: "report.p10.daily_vitals_title", defaultValue: "Daily Vitals Checkup")
        }
        static var noRecordsOnDay: String {
            String(localized: "report.p10.no_records_day", defaultValue: "No scans or home vitals recorded on this day.")
        }
        static var opticalScanMissingNote: String {
            String(localized: "report.p10.no_optical_today", defaultValue: "No optical fingertip scan logged on this day.")
        }

        // PDF Preview & AirPrint
        static var pdfPreviewTitle: String {
            String(localized: "report.p10.pdf_preview_title", defaultValue: "Doctor PDF")
        }
        static var airPrintAction: String {
            String(localized: "report.p10.airprint", defaultValue: "Print")
        }

        // Multi-Vital A4 Doctor PDF Sections
        static var sectionManualVitals: String {
            String(localized: "report.p10.pdf.manual_vitals", defaultValue: "HOME VITALS SUMMARY (MANUAL EXTERNAL DEVICES)")
        }
        static var sectionManualVitalsLog: String {
            String(localized: "report.p10.pdf.manual_log", defaultValue: "HOME VITALS LOG (CUFF · METER · OXIMETER)")
        }
        static var sectionMedicationAdherence: String {
            String(localized: "report.p10.pdf.med_adherence", defaultValue: "MEDICATION ADHERENCE (CARE PILLBOX)")
        }
        static var adherenceLabel: String {
            String(localized: "report.p10.pdf.adherence", defaultValue: "Adherence")
        }
        static var dosesTakenLabel: String {
            String(localized: "report.p10.pdf.doses", defaultValue: "Doses")
        }
        static var activeMedsLabel: String {
            String(localized: "report.p10.pdf.active_meds", defaultValue: "Active Regimen")
        }
        static var colType: String {
            String(localized: "report.p10.pdf.col_type", defaultValue: "Vital")
        }
        static var colReading: String {
            String(localized: "report.p10.pdf.col_reading", defaultValue: "Reading")
        }
        static var colContext: String {
            String(localized: "report.p10.pdf.col_context", defaultValue: "Status / Context")
        }
        static var colSource: String {
            String(localized: "report.p10.pdf.col_source", defaultValue: "Source")
        }
        static var fastingAvgLabel: String {
            String(localized: "report.p10.pdf.fasting_avg", defaultValue: "Fasting")
        }
        static var afterMealAvgLabel: String {
            String(localized: "report.p10.pdf.after_meal_avg", defaultValue: "After Meal")
        }
        static var lowestSpO2Label: String {
            String(localized: "report.p10.pdf.lowest_spo2", defaultValue: "Lowest")
        }
        static var rangeLabel: String {
            String(localized: "report.p10.pdf.range", defaultValue: "Range")
        }
    }

    // MARK: - Coach Interactive Detail Sheets (Recovery · Vascular · Sleep/Walk)

    enum CoachDetail {
        // Recovery sheet
        static var recoveryEmptyTitle: String {
            String(localized: "coach.detail.recovery.empty_title", defaultValue: "Ready to Calibrate")
        }
        static var recoveryEmptySummary: String {
            String(localized: "coach.detail.recovery.empty_summary", defaultValue: "Take a calm 15-second fingertip pulse scan to estimate your daily heart-rate variability (HRV) recovery.")
        }
        static var recoveryEmptyTip: String {
            String(localized: "coach.detail.recovery.empty_tip", defaultValue: "Rest your finger lightly over the rear camera lens while seated comfortably.")
        }
        static var recoveryStrongTitle: String {
            String(localized: "coach.detail.recovery.strong_title", defaultValue: "Strong Recovery")
        }
        static var recoveryStrongSummary: String {
            String(localized: "coach.detail.recovery.strong_summary", defaultValue: "Your beat-to-beat variability is comfortably above your age-adjusted wellness reference, suggesting a well-rested autonomic balance.")
        }
        static var recoveryStrongTip: String {
            String(localized: "coach.detail.recovery.strong_tip", defaultValue: "Great day for a steady 20–30 minute walk or your normal light exercise routine.")
        }
        static var recoveryGoodTitle: String {
            String(localized: "coach.detail.recovery.good_title", defaultValue: "Balanced Recovery")
        }
        static var recoveryGoodSummary: String {
            String(localized: "coach.detail.recovery.good_summary", defaultValue: "Your heart-rate variability sits right in your normal everyday comfort zone.")
        }
        static var recoveryGoodTip: String {
            String(localized: "coach.detail.recovery.good_tip", defaultValue: "Keep a relaxed pace today, stay hydrated, and take a light afternoon stroll.")
        }
        static var recoveryLowTitle: String {
            String(localized: "coach.detail.recovery.low_title", defaultValue: "Take It Easy Today")
        }
        static var recoveryLowSummary: String {
            String(localized: "coach.detail.recovery.low_summary", defaultValue: "Your variability is lower than usual, which often follows shorter sleep, stress, or extra physical effort.")
        }
        static var recoveryLowTip: String {
            String(localized: "coach.detail.recovery.low_tip", defaultValue: "Try 1 minute of slow 4s-in / 6s-out breathing right now and aim for an earlier bedtime tonight.")
        }
        static var ageRefLabel: String {
            String(localized: "coach.detail.age_ref", defaultValue: "AGE TARGET")
        }
        static var actionTitle: String {
            String(localized: "coach.detail.action_title", defaultValue: "TODAY'S SUGGESTION")
        }
        static var startBreathing: String {
            String(localized: "coach.detail.start_breathing", defaultValue: "Start 1-Min Slow Breathing")
        }
        static var newPulseScan: String {
            String(localized: "coach.detail.new_pulse_scan", defaultValue: "Take Pulse Scan")
        }
        static var wellnessNote: String {
            String(localized: "coach.detail.wellness_note", defaultValue: "Wellness reference only — not a medical diagnosis.")
        }

        // Vascular sheet
        static var vascularLabel: String {
            String(localized: "coach.detail.vascular.label", defaultValue: "PULSE VASCULAR AGE")
        }
        static func vascularCalibrating(_ done: Int) -> String {
            String(localized: "coach.detail.vascular.calibrating", defaultValue: "Calibration \(done)/3 Complete")
        }
        static func vascularNeedMore(_ remaining: Int) -> String {
            String(localized: "coach.detail.vascular.need_more", defaultValue: "Complete \(remaining) more calm fingertip pulse scan(s) to unlock your personal Vascular Age estimate.")
        }
        static func vascularYounger(_ gapAbs: Int, age: Int) -> String {
            String(localized: "coach.detail.vascular.younger", defaultValue: "\(gapAbs) yrs younger than age \(age)")
        }
        static var vascularYoungerBody: String {
            String(localized: "coach.detail.vascular.younger_body", defaultValue: "Your pulse wave contour reflects flexible, resilient arterial wellness relative to your age group. Keep up daily walking and steady sleep.")
        }
        static func vascularMatched(age: Int) -> String {
            String(localized: "coach.detail.vascular.matched", defaultValue: "Matches chronological age (\(age))")
        }
        static var vascularMatchedBody: String {
            String(localized: "coach.detail.vascular.matched_body", defaultValue: "Your estimated arterial pulse profile aligns with your chronological age. Consistent morning measurements track long-term trends best.")
        }
        static func vascularHigher(_ gap: Int, age: Int) -> String {
            String(localized: "coach.detail.vascular.higher", defaultValue: "+\(gap) yrs above age \(age)")
        }
        static var vascularHigherBody: String {
            String(localized: "coach.detail.vascular.higher_body", defaultValue: "Pulse wave timing can shift temporarily with stress, dehydration, or elevated blood pressure. Compare across several calm mornings.")
        }
        static func scanStep(_ step: Int) -> String {
            String(localized: "coach.detail.scan_step", defaultValue: "Scan \(step)")
        }
        static var startCalibration: String {
            String(localized: "coach.detail.start_calibration", defaultValue: "Start Calibration Scan")
        }
        static var openTrends: String {
            String(localized: "coach.detail.open_trends", defaultValue: "View Multi-Vital Trends")
        }
        static var vascularDisclaimer: String {
            String(localized: "coach.detail.vascular_disclaimer", defaultValue: "Estimated from optical pulse waveform morphology for wellness tracking only.")
        }

        // Sleep & Walk Activity sheet
        static var hkConnectedDesc: String {
            String(localized: "coach.detail.hk_connected_desc", defaultValue: "Sleep, daily steps, and external readings stay in sync automatically with Apple Health.")
        }
        static var hkDisconnectedDesc: String {
            String(localized: "coach.detail.hk_disconnected_desc", defaultValue: "Connect Apple Health to automatically track sleep, daily steps, and sync your logged vitals.")
        }
        static var syncing: String {
            String(localized: "coach.detail.syncing", defaultValue: "Syncing…")
        }
        static var syncNow: String {
            String(localized: "coach.detail.sync_now", defaultValue: "Sync Apple Health Now")
        }
        static var connectHK: String {
            String(localized: "coach.detail.connect_hk", defaultValue: "Connect Apple Health")
        }
    }

    // MARK: - Manage Readings & History Editor Sheet

    enum LogEditor {
        static var manageTitle: String {
            String(localized: "log.manage.title", defaultValue: "Manage Readings")
        }
        static var filterAll: String {
            String(localized: "log.filter.all", defaultValue: "All")
        }
        static var emptyState: String {
            String(localized: "log.empty", defaultValue: "No readings recorded yet.")
        }
        static var deleteConfirmTitle: String {
            String(localized: "log.delete.confirm_title", defaultValue: "Delete this reading?")
        }
        static var deleteConfirmBody: String {
            String(localized: "log.delete.confirm_body", defaultValue: "This removes the entry from HeartBeatLens. Records already stored in Apple Health are not deleted.")
        }
        static var editTime: String {
            String(localized: "log.edit.time", defaultValue: "Time")
        }
        static var editMealContext: String {
            String(localized: "log.edit.meal", defaultValue: "Meal Context")
        }
        static var notePlaceholder: String {
            String(localized: "log.edit.note_placeholder", defaultValue: "Optional note (e.g. after rest)")
        }
        static var scanNoteTitle: String {
            String(localized: "log.edit.note_title", defaultValue: "Scan Note")
        }
        static var saveChanges: String {
            String(localized: "log.edit.save_changes", defaultValue: "Save Changes")
        }
    }

    // MARK: - StoreKit 2 Paywall & Pro Membership

    enum Paywall {
        static var headline: String {
            String(localized: "paywall.headline", defaultValue: "Complete Daily Heart Care")
        }
        static var subheadline: String {
            String(localized: "paywall.subheadline", defaultValue: "Unlimited pulse scans, doctor PDFs, and smart reminders.")
        }
        static var ctaContinue: String {
            String(localized: "paywall.cta.continue", defaultValue: "Continue")
        }
        static var lifetimeTitle: String {
            String(localized: "paywall.plan.lifetime.title", defaultValue: "Lifetime")
        }
        static var lifetimeSubtitle: String {
            String(localized: "paywall.plan.lifetime.subtitle", defaultValue: "Pay once · Own forever")
        }
        static var yearlyTitle: String {
            String(localized: "paywall.plan.yearly.title", defaultValue: "Annual")
        }
        static var weeklyTitle: String {
            String(localized: "paywall.plan.weekly.title", defaultValue: "Weekly")
        }
        static var weeklySubtitle: String {
            String(localized: "paywall.plan.weekly.subtitle", defaultValue: "Flexible weekly plan")
        }
        static var bestValue: String {
            String(localized: "paywall.badge.best_value", defaultValue: "BEST VALUE")
        }
        static var oneTime: String {
            String(localized: "paywall.cycle.one_time", defaultValue: "one-time")
        }
        static var perYear: String {
            String(localized: "paywall.cycle.per_year", defaultValue: "/ year")
        }
        static var perWeek: String {
            String(localized: "paywall.cycle.per_week", defaultValue: "/ week")
        }
        static func approxMonthly(_ price: String) -> String {
            String(localized: "paywall.plan.approx_monthly", defaultValue: "Only \(price) / month")
        }
        static func disclosureLifetime(_ price: String) -> String {
            String(localized: "paywall.disclosure.lifetime", defaultValue: "One-time payment of \(price). No recurring charges.")
        }
        static func disclosureYearly(_ price: String) -> String {
            String(localized: "paywall.disclosure.yearly", defaultValue: "\(price)/year. Auto-renews until cancelled in Apple ID Settings.")
        }
        static func disclosureWeekly(_ price: String) -> String {
            String(localized: "paywall.disclosure.weekly", defaultValue: "\(price)/week. Auto-renews until cancelled in Apple ID Settings.")
        }
        static var loadingPlans: String {
            String(localized: "paywall.loading", defaultValue: "Loading plans…")
        }
        static var plansUnavailable: String {
            String(localized: "paywall.unavailable", defaultValue: "Plans are temporarily unavailable.")
        }
        static var processing: String {
            String(localized: "paywall.processing", defaultValue: "Processing…")
        }
        static var termsShort: String {
            String(localized: "paywall.footer.terms", defaultValue: "Terms")
        }
        static var privacyShort: String {
            String(localized: "paywall.footer.privacy", defaultValue: "Privacy")
        }
        static var restoreShort: String {
            String(localized: "paywall.footer.restore", defaultValue: "Restore")
        }
        static var restoreAlertTitle: String {
            String(localized: "paywall.restore.title", defaultValue: "Restore Purchases")
        }
        static var restoreNone: String {
            String(localized: "paywall.restore.none", defaultValue: "No previous Pro purchase was found for this Apple ID.")
        }

        enum Cards {
            static var scanTitle: String {
                String(localized: "paywall.card.scan.title", defaultValue: "Unlimited Pulse Scans")
            }
            static var scanSubtitle: String {
                String(localized: "paywall.card.scan.subtitle", defaultValue: "Track heart rate, HRV & vascular age anytime")
            }
            static var medsTitle: String {
                String(localized: "paywall.card.meds.title", defaultValue: "Smart Pillbox & Alarms")
            }
            static var medsSubtitle: String {
                String(localized: "paywall.card.meds.subtitle", defaultValue: "Unlimited medications & strong iOS alerts")
            }
            static var insightsTitle: String {
                String(localized: "paywall.card.insights.title", defaultValue: "30D & 90D Trends")
            }
            static var insightsSubtitle: String {
                String(localized: "paywall.card.insights.subtitle", defaultValue: "Spot long-term blood pressure & recovery shifts")
            }
            static var pdfTitle: String {
                String(localized: "paywall.card.pdf.title", defaultValue: "Doctor PDF & Print")
            }
            static var pdfSubtitle: String {
                String(localized: "paywall.card.pdf.subtitle", defaultValue: "Export clean A4 summaries for every clinic visit")
            }
            static var healthTitle: String {
                String(localized: "paywall.card.health.title", defaultValue: "Apple Health Sync")
            }
            static var healthSubtitle: String {
                String(localized: "paywall.card.health.subtitle", defaultValue: "Keep BP, glucose, SpO₂ & heart rate in sync")
            }
        }
    }


    // MARK: - 60+ Ultra-Minimal Onboarding (Strictly ≤ 2 Words Per Copy!)

    enum Onboarding {
        static var stageScan: String {
            String(localized: "onboarding.stage.scan", defaultValue: "Pulse Scan")
        }
        static var stageMeasure: String {
            String(localized: "onboarding.stage.measure", defaultValue: "Log Vitals")
        }
        static var stageCoach: String {
            String(localized: "onboarding.stage.coach", defaultValue: "Daily Coach")
        }
        static var stageCare: String {
            String(localized: "onboarding.stage.care", defaultValue: "Smart Care")
        }
        static var stageReport: String {
            String(localized: "onboarding.stage.report", defaultValue: "Doctor PDF")
        }
        static var stageProfile: String {
            String(localized: "onboarding.stage.profile", defaultValue: "Your Profile")
        }
        static var stageReady: String {
            String(localized: "onboarding.stage.ready", defaultValue: "Get Ready")
        }
        static var getStarted: String {
            String(localized: "onboarding.cta.start", defaultValue: "Get Started")
        }
        static var next: String {
            String(localized: "onboarding.cta.next", defaultValue: "Next")
        }
        static var startScan: String {
            String(localized: "onboarding.cta.scan", defaultValue: "Start Scan")
        }
        static var skip: String {
            String(localized: "onboarding.cta.skip", defaultValue: "Skip")
        }
        static var requiredBadge: String {
            String(localized: "onboarding.badge.required", defaultValue: "Required")
        }
        static var prepCoverLens: String {
            String(localized: "onboarding.prep.cover", defaultValue: "Cover Lens")
        }
        static var prepHoldStill: String {
            String(localized: "onboarding.prep.still", defaultValue: "Hold Still")
        }
        static var prepOnDevice: String {
            String(localized: "onboarding.prep.device", defaultValue: "On Device")
        }
        static var cameraReady: String {
            String(localized: "onboarding.camera.ready", defaultValue: "Camera Ready")
        }
        static var allowCamera: String {
            String(localized: "onboarding.camera.allow", defaultValue: "Allow Camera")
        }
        static var cameraOffTitle: String {
            String(localized: "onboarding.camera.off", defaultValue: "Camera Off")
        }
        static var openSettings: String {
            String(localized: "onboarding.camera.settings", defaultValue: "Open Settings")
        }
        static var stageRoutine: String {
            String(localized: "onboarding.stage.routine", defaultValue: "Daily Routine")
        }
        static var sleepLabel: String {
            String(localized: "onboarding.routine.sleep", defaultValue: "Typical Sleep")
        }
        static var sleepShort: String {
            String(localized: "onboarding.routine.sleep_short", defaultValue: "< 6 hrs")
        }
        static var sleepTypical: String {
            String(localized: "onboarding.routine.sleep_typical", defaultValue: "6–8 hrs")
        }
        static var sleepLong: String {
            String(localized: "onboarding.routine.sleep_long", defaultValue: "8+ hrs")
        }
        static var bmiLabel: String {
            String(localized: "onboarding.profile.bmi", defaultValue: "BMI")
        }
        static var baselineTitle: String {
            String(localized: "onboarding.profile.baseline", defaultValue: "Your Baseline")
        }
        static var ahaGuide: String {
            String(localized: "onboarding.aha.guide", defaultValue: "American Heart Association")
        }
        static var ahaSubtitle: String {
            String(localized: "onboarding.aha.subtitle", defaultValue: "Home Blood Pressure Monitoring Guide")
        }
        static var wellnessOnly: String {
            String(localized: "onboarding.wellness.only", defaultValue: "Wellness Only")
        }
    }


    // MARK: - Hardware Settings, Support, Membership & Medical Sources

    enum SettingsV2 {
        static var sectionHealthCare: String {
            String(localized: "settings.v2.section.health_care", defaultValue: "Health & Care")
        }
        static var sectionPreferences: String {
            String(localized: "settings.v2.section.preferences", defaultValue: "Units & Sensor")
        }
        static var sectionSupport: String {
            String(localized: "settings.v2.section.support", defaultValue: "Support & Community")
        }
        static var sectionSourcesLegal: String {
            String(localized: "settings.v2.section.legal", defaultValue: "Sources & Legal")
        }

        // Membership card
        static var membershipActive: String {
            String(localized: "settings.v2.pro.active", defaultValue: "HeartBeatLens Pro")
        }
        static var proActiveBadge: String {
            String(localized: "settings.v2.pro.badge", defaultValue: "Active")
        }
        static var manageSubscription: String {
            String(localized: "settings.v2.pro.manage", defaultValue: "Manage")
        }
        static var proBannerSubtitle: String {
            String(localized: "settings.v2.pro.subtitle", defaultValue: "Unlimited scans, doctor PDFs & smart alarms")
        }
        static var restorePurchases: String {
            String(localized: "settings.v2.pro.restore", defaultValue: "Restore Purchases")
        }

        // Health & Care rows
        static var personalInfo: String {
            String(localized: "settings.v2.profile.row", defaultValue: "Personal Profile")
        }
        static var bidirectionalBadge: String {
            String(localized: "settings.v2.hk.sync_badge", defaultValue: "Two-Way Sync")
        }
        static var replayGuide: String {
            String(localized: "settings.v2.replay_guide", defaultValue: "Replay Walkthrough")
        }

        // Support & Community
        static var contactSupport: String {
            String(localized: "settings.v2.support.mail", defaultValue: "Contact Support")
        }
        static var supportMailSubject: String {
            String(localized: "settings.v2.support.subject", defaultValue: "HeartBeatLens Support")
        }
        static var noMailTitle: String {
            String(localized: "settings.v2.support.nomail_title", defaultValue: "Email Copied")
        }
        static func noMailBody(_ email: String) -> String {
            String(localized: "settings.v2.support.nomail_body", defaultValue: "Mail is not configured on this iPhone. We copied \(email) to your clipboard.")
        }
        static var faq: String {
            String(localized: "settings.v2.support.faq", defaultValue: "FAQ")
        }
        static var shareApp: String {
            String(localized: "settings.v2.support.share", defaultValue: "Share HeartBeatLens")
        }
        static var shareAppMessage: String {
            String(localized: "settings.v2.support.share_msg", defaultValue: "Track heart rate, blood pressure, glucose, and medications with HeartBeatLens.")
        }
        static var rateApp: String {
            String(localized: "settings.v2.support.rate", defaultValue: "Rate HeartBeatLens")
        }

        // Sources & Legal
        static var healthSources: String {
            String(localized: "settings.v2.sources.title", defaultValue: "Health Sources")
        }
        static var privacyPolicy: String {
            String(localized: "settings.v2.legal.privacy", defaultValue: "Privacy Policy")
        }
        static var termsOfUse: String {
            String(localized: "settings.v2.legal.terms", defaultValue: "Terms of Use")
        }

        enum Sources {
            static var catBP: String {
                String(localized: "settings.v2.src.cat.bp", defaultValue: "Blood Pressure")
            }
            static var catGlucose: String {
                String(localized: "settings.v2.src.cat.glucose", defaultValue: "Blood Glucose")
            }
            static var catHeartRate: String {
                String(localized: "settings.v2.src.cat.hr", defaultValue: "Heart Rate")
            }
            static var catHRV: String {
                String(localized: "settings.v2.src.cat.hrv", defaultValue: "Recovery (HRV)")
            }
            static var catOxygen: String {
                String(localized: "settings.v2.src.cat.spo2", defaultValue: "Blood Oxygen")
            }
            static var catActivity: String {
                String(localized: "settings.v2.src.cat.activity", defaultValue: "Daily Activity")
            }
            static var catSleep: String {
                String(localized: "settings.v2.src.cat.sleep", defaultValue: "Sleep")
            }

            static var titleAHA: String {
                String(localized: "settings.v2.src.aha_bp", defaultValue: "American Heart Association – High Blood Pressure")
            }
            static var titleADA: String {
                String(localized: "settings.v2.src.ada_glu", defaultValue: "American Diabetes Association – Blood Glucose")
            }
            static var titleAHAHeart: String {
                String(localized: "settings.v2.src.aha_hr", defaultValue: "American Heart Association – Target Heart Rates")
            }
            static var titleHarvard: String {
                String(localized: "settings.v2.src.harvard_hrv", defaultValue: "Harvard Health – Heart Rate Variability")
            }
            static var titleCDC: String {
                String(localized: "settings.v2.src.cdc_spo2", defaultValue: "CDC – Pulse Oximetry Overview")
            }
            static var titleWHO: String {
                String(localized: "settings.v2.src.who_act", defaultValue: "World Health Organization – Physical Activity")
            }
            static var titleNSF: String {
                String(localized: "settings.v2.src.nsf_sleep", defaultValue: "National Sleep Foundation – Sleep Duration")
            }
        }
    }

}
