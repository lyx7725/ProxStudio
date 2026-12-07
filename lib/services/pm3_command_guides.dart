import '../models/pm3_command_spec.dart';
import 'pm3_command_summaries_zh.dart';

/// 命令中文技术说明模型
class CommandGuide {
  final String summary; // 功能简述（左侧列表 2-3 行完整展示核心用途）
  final String whenToUse; // 使用场景
  final String? riskWarning; // 写入/擦除/锁卡等不可逆操作警示

  const CommandGuide({
    required this.summary,
    required this.whenToUse,
    this.riskWarning,
  });
}

/// Proxmark3 高频与核心协议命令技术文档库（专业克制语气，保留标准英文术语）
class Pm3CommandGuides {
  static int get count => guides.length;

  static CommandGuide? find(String fullCommand) {
    return guides[fullCommand.trim().toLowerCase()];
  }

  /// 获取任意命令的中文简述（优先手写详细文档，其次全量中文简述库，最后兜底官方描述）
  static String summaryFor(String fullCommand, [String fallback = '']) {
    final key = fullCommand.trim().toLowerCase();
    return guides[key]?.summary ??
        Pm3CommandSummariesZh.find(key) ??
        fallback;
  }

  /// 根据参数定义生成准确的格式填写提示
  static String formatHintForOption(Pm3CommandOption opt) {
    final ph = (opt.valuePlaceholder ?? opt.positionalName ?? '').toLowerCase();
    final desc = opt.description.toLowerCase();

    if (opt.enumChoices.isNotEmpty) {
      return '可选值：${opt.enumChoices.join(" / ")}（可点击下方快捷填入）';
    }
    if (ph.contains('hex') || desc.contains('hex') || desc.contains('key')) {
      if (desc.contains('6 hex') || desc.contains('key')) {
        return '16 进制密钥，12 位字符，不带 0x 前缀（例如 FFFFFFFFFFFF）';
      }
      if (desc.contains('16') || desc.contains('block data')) {
        return '16 进制块数据，32 位字符，不带 0x 前缀（例如 00112233...）';
      }
      if (desc.contains('uid') || desc.contains('id')) {
        return '16 进制 UID / 卡号，不带 0x 前缀（例如 11223344 或 0F0368568B）';
      }
      return '16 进制数据，不带 0x 前缀（仅允许 0-9、A-F）';
    }
    if (ph.contains('dec') ||
        ph.contains('ms') ||
        ph.contains('num') ||
        desc.contains('sector') ||
        desc.contains('block')) {
      return '十进制整数（例如 0、1、3、64）';
    }
    if (ph.contains('fn') ||
        ph.contains('file') ||
        desc.contains('filename') ||
        desc.contains('file')) {
      return '本地文件名或完整路径（例如 mfc_default_keys.dic 或 dump.bin）';
    }
    if (ph.contains('bin')) {
      return '二进制位串（仅允许 0 和 1）';
    }
    if (ph.contains('str') || ph.contains('text')) {
      return '文本字符串，含空格时建议用双引号包裹';
    }
    return '按参数说明格式填写，留空则使用默认行为';
  }

  static const Map<String, CommandGuide> guides = {
    // =========================================================================
    // 1. 硬件、系统与脚本（15 条）
    // =========================================================================
    'auto': CommandGuide(
      summary: '自动依次执行低频（LF）与高频（HF）寻卡并识别协议类型。',
      whenToUse: '未知目标卡片的工作频段与协议类型时，用于快速确定后续操作入口。',
    ),
    'hw status': CommandGuide(
      summary: '查询 Proxmark3 硬件运行状态，包括内存占用、FPGA 模式与设备连接健康度。',
      whenToUse: '排查连接异常、确认固件通信是否正常，或查看当前设备资源状态时使用。',
    ),
    'hw version': CommandGuide(
      summary: '读取硬件型号、Bootloader、ARM 固件及 FPGA 镜像的详细版本信息。',
      whenToUse: '核对客户端与固件版本是否匹配，或在刷写固件前确认硬件平台时使用。',
    ),
    'hw tune': CommandGuide(
      summary: '测量 LF（125kHz/134kHz）与 HF（13.56MHz）天线谐振电压，评估天线状态。',
      whenToUse: '出现读卡距离过短、通信丢包或更换天线后，校验天线谐振是否达标。',
    ),
    'hw ping': CommandGuide(
      summary: '向硬件发送 USB / 串口回环测试包，验证双向链路连通性与延迟。',
      whenToUse: '排查串口假死、线缆接触不良或通信超时问题时使用。',
    ),
    'hw dbg': CommandGuide(
      summary: '设置设备端调试日志级别（0=关闭，1=错误，2=信息，3=调试，4=详细）。',
      whenToUse: '分析协议交互细节、定位读写或认证失败原因时提高日志输出级别。',
    ),
    'hw reset': CommandGuide(
      summary: '触发 Proxmark3 硬件软复位，重启单片机并重置当前运行态。',
      whenToUse: '设备处于异常挂起状态或需要退出当前底层模式时使用。',
      riskWarning: '执行复位会导致当前串口连接短暂中断，复位完成后需重新连接设备。',
    ),
    'hw setlfdivisor': CommandGuide(
      summary: '手动设置低频采样分频系数（如 125kHz 对应 95，134kHz 对应 88）。',
      whenToUse: '调试非标准载波频率的低频标签（如 134.2kHz 动物芯片）时使用。',
    ),
    'hw tearoff': CommandGuide(
      summary: '配置下一次写操作触发的射频断电（Tear-off）精确延迟时间（微秒级）。',
      whenToUse: '针对特定 EEPROM / OTP 块执行 Tear-off 写中断实验或计数器测试时使用。',
      riskWarning: 'Tear-off 属于硬件级写中断操作，存在导致目标卡片存储区损坏的风险。',
    ),
    'prefs show': CommandGuide(
      summary: '输出客户端当前的全局偏好配置（保存目录、颜色方案、默认参数等）。',
      whenToUse: '确认 dump 文件默认输出路径或排查客户端配置项时使用。',
    ),
    'script list': CommandGuide(
      summary: '列出客户端 scripts 目录下所有可执行的 Lua 与 Python 扩展脚本。',
      whenToUse: '查找官方内置的协议解析脚本或批处理工具脚本时使用。',
    ),
    'script run': CommandGuide(
      summary: '运行指定的 Lua 或 Python 脚本文件，支持通过参数传递运行选项。',
      whenToUse: '需要执行定制化解析、自动化任务或特定行业卡片处理脚本时使用。',
    ),
    'msleep': CommandGuide(
      summary: '在批处理命令流中暂停指定的毫秒数。',
      whenToUse: '编写批处理流程时，在连续射频操作之间插入等待间隔。',
    ),
    'rem': CommandGuide(
      summary: '向控制台与日志输出一条带时间戳的注释文本，不向硬件发送指令。',
      whenToUse: '在批处理脚本或测试记录中标记阶段节点。',
    ),
    'clear': CommandGuide(
      summary: '清空客户端交互终端的当前屏幕缓冲区。',
      whenToUse: '终端输出过多时清理视野，不影响硬件状态。',
    ),

    // =========================================================================
    // 2. Mifare Classic 全流程（42 条）
    // =========================================================================
    'hf mf info': CommandGuide(
      summary: '读取 Mifare Classic 卡片摘要信息，检测 PRNG 强度、SAK/ATQA 及 Magic Card 特征。',
      whenToUse: '接触 Mifare Classic 卡片时的首条诊断命令，用于判断 PRNG 类型与是否为 Gen1a/Gen2/Gen4。',
    ),
    'hf mf chk': CommandGuide(
      summary: '使用单条密钥或指定字典文件，对 Mifare Classic 指定或全部扇区执行密钥验证。',
      whenToUse: '验证自定义密钥或指定字典是否适用于当前卡片，支持指定 Key A / Key B。',
    ),
    'hf mf fchk': CommandGuide(
      summary: '基于多线程流水线的高速密钥字典校验，验证全部扇区的 Key A 与 Key B。',
      whenToUse: '使用大型字典（如 mfc_default_keys.dic）对 Mifare Classic 卡片进行全扇区验密时首选。',
    ),
    'hf mf autopwn': CommandGuide(
      summary: '自动串联字典验密、Nested / Hardnested / Darkside 密钥恢复与全卡数据转储（Dump）。',
      whenToUse: '需要对 Mifare Classic 卡片执行完整的密钥恢复与数据备份流程时使用。',
    ),
    'hf mf dump': CommandGuide(
      summary: '使用已获取的密钥文件读取 Mifare Classic 全卡所有扇区，导出为 .bin / .json 文件。',
      whenToUse: '完成全部或部分扇区密钥验证后，将卡片存储内容完整转储至本地。',
    ),
    'hf mf restore': CommandGuide(
      summary: '将本地 .bin / .eml / .json 转储文件按密钥逐块写回目标 Mifare Classic 卡片。',
      whenToUse: '将已备份的卡片镜像写入空白卡或目标卡（写 Block 0 需目标卡支持 CUID / Gen2）。',
      riskWarning: '会直接覆写目标卡各扇区数据及控制块，执行前请核对源镜像与目标卡密钥。',
    ),
    'hf mf rdbl': CommandGuide(
      summary: '使用指定密钥读取 Mifare Classic 单个数据块（16 字节）并输出 Hex 与 ASCII。',
      whenToUse: '需要核查特定块的数据、余额结构或扇区尾块（Sector Trailer）访问控制位时使用。',
    ),
    'hf mf wrbl': CommandGuide(
      summary: '使用指定密钥向 Mifare Classic 单个数据块写入 16 字节十六进制数据。',
      whenToUse: '修改特定数据块内容、更新密钥或调整访问控制位（Access Bits）时使用。',
      riskWarning: '写操作不可逆。写入扇区尾块（每扇区最后一块）时若访问控制位校验错误，将永久锁死该扇区。',
    ),
    'hf mf rdsc': CommandGuide(
      summary: '使用指定密钥一次性读取单个扇区的全部数据块（4 块或 4K 卡高扇区 16 块）。',
      whenToUse: '集中检查某个扇区的完整数据结构与尾块权限配置时使用。',
    ),
    'hf mf wrsc': CommandGuide(
      summary: '使用指定密钥向指定扇区批量写入数据块。',
      whenToUse: '需要整扇区更新业务数据或批量恢复单个扇区内容时使用。',
      riskWarning: '会覆盖目标扇区原有数据，写入前请确认扇区号与块数据无误。',
    ),
    'hf mf nested': CommandGuide(
      summary: 'Nested 攻击：利用至少一个已知密钥，基于 Weak PRNG 漏洞恢复同卡其余扇区的密钥。',
      whenToUse: '`hf mf info` 显示 Weak PRNG 且已通过字典验证获得至少一个扇区密钥时使用。',
    ),
    'hf mf hardnested': CommandGuide(
      summary: 'Hardnested 攻击：针对 Hardened PRNG 卡片，利用已知密钥采集加密随机数并离线恢复目标扇区密钥。',
      whenToUse: '卡片具备抗普通 Nested 的强化 PRNG（Hardened PRNG），但已掌握至少一个有效密钥时使用。',
    ),
    'hf mf darkside': CommandGuide(
      summary: 'Darkside 攻击：在无任何已知密钥条件下，利用早期 Mifare Classic 芯片 NACK 响应泄露恢复首个密钥。',
      whenToUse: '全卡字典验密均未命中且卡片存在 NACK 漏洞时，用于获取第一个突破口密钥。',
    ),
    'hf mf staticnested': CommandGuide(
      summary: 'Staticnested 攻击：针对固定随机数（Static Encrypted Nonce）兼容芯片的密钥恢复算法。',
      whenToUse: '`hf mf info` 提示 Static encrypted nonce（常见于部分国产兼容芯片）时使用。',
    ),
    'hf mf nack': CommandGuide(
      summary: '检测当前 Mifare Classic 卡片是否存在可用于 Darkside 攻击的 NACK 漏洞。',
      whenToUse: '在执行 Darkside 攻击前，快速确认目标芯片是否受该漏洞影响。',
    ),
    'hf mf acl': CommandGuide(
      summary: '解析 3 字节访问控制位（Access Bits）十六进制值，输出各数据块与尾块的读写权限矩阵。',
      whenToUse: '修改扇区尾块前校验 Access Bits 合法性，防止误写导致扇区永久锁定。',
    ),
    'hf mf list': CommandGuide(
      summary: '以 Mifare Classic / Crypto-1 协议格式解析当前缓冲区中的射频通信追踪记录（Trace）。',
      whenToUse: '配合 `hf mf sniff` 抓包后，查看读卡器与卡片之间的认证及读写帧序列。',
    ),
    'hf mf decrypt': CommandGuide(
      summary: '在已知密钥流或 Crypto-1 内部状态的条件下，离线解密捕获的加密通信字节。',
      whenToUse: '分析 Sniff 抓包数据中的加密载荷时使用。',
    ),
    'hf mf cgetuid': CommandGuide(
      summary: '通过 Gen1a 后门指令直接读取 Magic Card（UID 卡）的卡号，无需认证密钥。',
      whenToUse: '确认卡片是否支持 Gen1a 后门或快速读取 Gen1a 卡片的当前 UID 时使用。',
    ),
    'hf mf csetuid': CommandGuide(
      summary: '通过 Gen1a 后门指令直接改写 Magic Card Block 0 中的 UID 及 BCC 校验字节。',
      whenToUse: '需要修改 Gen1a 卡片卡号（支持 4 字节或 7 字节 UID）时使用。',
      riskWarning: '会直接覆写 Block 0 厂商块中的 UID、ATQA、SAK 与 BCC，仅适用于 Gen1a Magic Card。',
    ),
    'hf mf cwipe': CommandGuide(
      summary: '通过 Gen1a 后门指令清空全部扇区数据，并将所有扇区尾块重置为默认密钥 FFFFFFFFFFFF。',
      whenToUse: '需要初始化旧 Gen1a Magic Card 或修复被异常访问位锁定的 Gen1a 卡片时使用。',
      riskWarning: '会清空卡片全部扇区内容，操作不可恢复。',
    ),
    'hf mf cload': CommandGuide(
      summary: '通过 Gen1a 后门指令将本地 .bin / .eml / .json 镜像全量写入 Magic Card（含 Block 0）。',
      whenToUse: '将完整 Dump 文件写入 Gen1a 空白卡以复现原卡数据与 UID 时使用。',
      riskWarning: '会无视原有密钥直接覆写整张 Gen1a 卡片的所有扇区（含 Block 0）。',
    ),
    'hf mf csave': CommandGuide(
      summary: '通过 Gen1a 后门指令免密钥读取整张 Magic Card 的全部扇区并保存为镜像文件。',
      whenToUse: '在未知密钥情况下直接备份 Gen1a 卡片完整内容时使用。',
    ),
    'hf mf cgetblk': CommandGuide(
      summary: '通过 Gen1a 后门指令免密钥读取指定单个数据块（16 字节）。',
      whenToUse: '快速检查 Gen1a 卡片的 Block 0 或任意数据块内容时使用。',
    ),
    'hf mf csetblk': CommandGuide(
      summary: '通过 Gen1a 后门指令免密钥写入指定单个数据块（支持 Block 0）。',
      whenToUse: '单独修改 Gen1a 卡片的厂商块或某个特定扇区数据块时使用。',
      riskWarning: '直接改写目标块，写入 Block 0 时需确保 BCC 校验字节计算正确。',
    ),
    'hf mf cgetsc': CommandGuide(
      summary: '通过 Gen1a 后门指令免密钥读取指定扇区的全部数据块。',
      whenToUse: '查看 Gen1a 卡片某个完整扇区的数据与密钥尾块时使用。',
    ),
    'hf mf eload': CommandGuide(
      summary: '将本地 Dump 文件加载到 Proxmark3 设备端的模拟内存（Emulator Memory）中。',
      whenToUse: '准备执行 `hf mf sim` 进行 Mifare Classic 卡片模拟之前必用。',
    ),
    'hf mf esave': CommandGuide(
      summary: '将 Proxmark3 设备端模拟内存中的当前卡片数据导出保存为本地文件。',
      whenToUse: '模拟卡片被读卡器写入数据后，将变更后的内存内容保存下来进行分析。',
    ),
    'hf mf egetblk': CommandGuide(
      summary: '读取 Proxmark3 设备端模拟内存中的指定单个数据块。',
      whenToUse: '检查已加载至模拟器内存中的某块数据是否与预期一致时使用。',
    ),
    'hf mf esetblk': CommandGuide(
      summary: '修改 Proxmark3 设备端模拟内存中的指定单个数据块。',
      whenToUse: '在模拟测试过程中临时修改某块数据（无需重新加载整张 Dump）时使用。',
    ),
    'hf mf eview': CommandGuide(
      summary: '以格式化表格打印 Proxmark3 设备端模拟内存中的全部扇区数据。',
      whenToUse: '快速核对当前模拟内存中的卡片结构、UID 与各扇区内容时使用。',
    ),
    'hf mf sim': CommandGuide(
      summary: '使用 Proxmark3 模拟一张 Mifare Classic 卡片与外部读卡器交互（需先 eload 数据）。',
      whenToUse: '测试读卡器行为、验证复制镜像有效性，或捕获读卡器发送的认证密钥（MFKey32）。',
    ),
    'hf mf sniff': CommandGuide(
      summary: '被动监听读卡器与 Mifare Classic 卡片之间的完整射频通信并记录至 Trace 缓冲区。',
      whenToUse: '配合 `hf mf list` 分析认证流程、提取随机数或进行协议逆向时使用。',
    ),
    'hf mf view': CommandGuide(
      summary: '离线解析并格式化展示本地 .bin / .eml / .json 格式的 Mifare 转储文件。',
      whenToUse: '在不连接卡片的情况下查看镜像的扇区布局、密钥与访问控制位。',
    ),
    'hf mf value': CommandGuide(
      summary: '对 Mifare Classic 电子钱包块（Value Block）执行读取、加值、减值或传输操作。',
      whenToUse: '读取或调试采用标准 Value Block 编码的余额块时使用。',
      riskWarning: '加值与减值操作会直接修改卡片上的钱包块数值。',
    ),
    'hf mf mad': CommandGuide(
      summary: '解析 Mifare Application Directory（MAD）应用目录，列出卡内已注册的应用 AID 分布。',
      whenToUse: '分析标准多应用卡或 NDEF 卡片的扇区分配情况时使用。',
    ),
    'hf mf ndefread': CommandGuide(
      summary: '读取并解码存储于 Mifare Classic 卡片中的 NFC NDEF 记录（URL / 文本等）。',
      whenToUse: '检查 Mifare Classic NFC 标签内的 NDEF 负载内容时使用。',
    ),
    'hf mf gen3uid': CommandGuide(
      summary: '通过专用 APDU 指令修改 Gen3 Magic Card 的 UID。',
      whenToUse: '目标卡片为 Gen3（APDU 型）Magic Card 且需要更新卡号时使用。',
      riskWarning: '会直接修改 Gen3 卡片 UID，部分 Gen3 卡片仅支持有限次写入或可被锁定。',
    ),
    'hf mf gen3blk': CommandGuide(
      summary: '通过专用 APDU 指令覆写 Gen3 Magic Card 的 Block 0 厂商块数据。',
      whenToUse: '需要完整更新 Gen3 卡片的 UID、BCC、SAK、ATQA 与厂商字节时使用。',
      riskWarning: '写入前请确认 16 字节 Block 0 中的 BCC 校验正确。',
    ),
    'hf mf ginfo': CommandGuide(
      summary: '检测并读取 Gen4 GTU / Ultimate Magic Card 的当前固件模式与安全配置。',
      whenToUse: '确认卡片是否为 Gen4 Magic Card，或查看其当前模拟协议与密码状态时使用。',
    ),
    'hf mf setmod': CommandGuide(
      summary: '配置支持调制强度参数的特定 Magic Card 的射频负载调制模式。',
      whenToUse: '调试特定 Magic Card 在不同读卡器上的射频兼容性时使用。',
    ),
    'hf mf personalizenuid': CommandGuide(
      summary: '配置 Mifare Classic EV1 卡片的 UID 模式（如 7 字节 UID / 随机 UID / 4 字节 NUID）。',
      whenToUse: '针对 Mifare Classic EV1 卡片设置出厂 UID 行为时使用。',
      riskWarning: '部分 EV1 个性化配置位属于一次性写入（OTP），写入后不可逆转。',
    ),

    // =========================================================================
    // 3. HF 高频通用协议：14A / 14B / 15693 / MFU / DESFire / iClass / FeliCa / Legic / Topaz / EMV（66 条）
    // =========================================================================
    'hf search': CommandGuide(
      summary: '自动轮询识别 13.56MHz 高频卡片，覆盖 ISO14443A/B、ISO15693、iClass、FeliCa 等协议。',
      whenToUse: '确认目标高频卡片的具体协议标准与 UID 时作为第一步执行。',
    ),
    'hf tune': CommandGuide(
      summary: '实时连续监测 13.56MHz 高频天线电压变化，用于定位最佳耦合位置。',
      whenToUse: '放置小尺寸标签或手机 NFC 线圈时，通过电压跌落寻找最佳读卡位置。',
    ),
    'hf list': CommandGuide(
      summary: '按指定协议解码并打印最近一次高频 Sniff 或读卡操作捕获的通信帧记录。',
      whenToUse: '执行 Sniff 或 Raw 指令后，审查读卡器与卡片之间的完整字节流往来。',
    ),
    'hf 14a info': CommandGuide(
      summary: '读取 ISO14443-A 卡片的完整标识参数（UID、ATQA、SAK、ATS）及芯片特征推断。',
      whenToUse: '需要确认任意 14443A 卡片（Mifare / NTAG / DESFire / CPU 卡）的底层芯片类型时使用。',
    ),
    'hf 14a reader': CommandGuide(
      summary: '执行标准 ISO14443-A 防冲突与选卡流程，输出卡片 UID、ATQA、SAK 等基础信息。',
      whenToUse: '快速读取 14443A 卡片卡号或验证物理场强连接是否稳定时使用。',
    ),
    'hf 14a apdu': CommandGuide(
      summary: '通过 ISO-DEP（ISO14443-4）向支持 APDU 的卡片发送标准指令并接收响应与状态字（SW1/SW2）。',
      whenToUse: '调试 CPU 卡、交通卡、银行卡应用（Select AID、Read Record 等）时使用。',
    ),
    'hf 14a raw': CommandGuide(
      summary: '向 ISO14443-A 卡片发送自定义原始十六进制帧（可选自动附加 CRC 与保持射频场）。',
      whenToUse: '发送非标准私有指令、后门指令或执行底层协议探测时使用。',
      riskWarning: '发送原始未校验帧可能触发卡片内部状态改变或不可逆写入。',
    ),
    'hf 14a sim': CommandGuide(
      summary: '使用指定 UID 与卡片类型模拟一张 ISO14443-A 卡片。',
      whenToUse: '验证仅校验 UID 的 14443A 读卡器或进行协议兼容性测试时使用。',
    ),
    'hf 14a sniff': CommandGuide(
      summary: '被动监听 ISO14443-A 读卡器与卡片之间的双向射频通信。',
      whenToUse: '捕获未知 14443A 卡片与读卡器的认证或 APDU 交互过程。',
    ),
    'hf 14a config': CommandGuide(
      summary: '配置 ISO14443-A 底层通信参数（如防冲突行为、BCC 校验、ATS 与时序选项）。',
      whenToUse: '调试异常卡片或绕过特定防冲突校验限制时使用。',
    ),
    'hf 14a ndefread': CommandGuide(
      summary: '读取 ISO14443-A 兼容标签（Type 2 / Type 4）中的 NDEF 数据记录。',
      whenToUse: '提取 NFC 名片、门禁标签或智能海报中的 NDEF 负载时使用。',
    ),
    'hf 14b info': CommandGuide(
      summary: '探测并读取 ISO14443-B 协议卡片的 PUPI、应用数据（AppData）与协议参数。',
      whenToUse: '识别二代证、部分交通卡及采用 14443B 标准的非接触式智能卡。',
    ),
    'hf 14b reader': CommandGuide(
      summary: '寻卡并读取 ISO14443-B 卡片的基础标识信息（PUPI / UID）。',
      whenToUse: '快速确认卡片是否响应 ISO14443-B 协议时使用。',
    ),
    'hf 14b dump': CommandGuide(
      summary: '读取并转储支持的 ISO14443-B（如 SRI512 / SRIX4K）卡片存储区内容。',
      whenToUse: '备份 SRI 系列 14443B 卡片的全部数据块时使用。',
    ),
    'hf 14b raw': CommandGuide(
      summary: '向 ISO14443-B 卡片发送自定义原始十六进制帧并打印返回响应。',
      whenToUse: '针对 14443B 卡片进行底层指令测试或私有协议调试时使用。',
    ),
    'hf 14b sniff': CommandGuide(
      summary: '被动监听 ISO14443-B 读卡器与卡片之间的双向通信。',
      whenToUse: '抓包分析 14443B 设备的交互指令与数据帧时使用。',
    ),
    'hf 14b apdu': CommandGuide(
      summary: '通过 ISO14443-4B 传输层向 14443B CPU 卡发送标准 APDU 指令。',
      whenToUse: '与支持 ISO-DEP 的 14443B 卡片应用交互时使用。',
    ),
    'hf 15 info': CommandGuide(
      summary: '读取 ISO15693（NFC Type 5）标签的 UID、厂商代码、AFI、DSFID 及块容量信息。',
      whenToUse: '识别图书馆标签、滑雪票、物流标签等 15693 高频远距离标签时使用。',
    ),
    'hf 15 reader': CommandGuide(
      summary: '轮询识别天线场内的 ISO15693 标签并打印 UID。',
      whenToUse: '快速读取 15693 标签卡号时使用。',
    ),
    'hf 15 dump': CommandGuide(
      summary: '顺序读取 ISO15693 标签的所有数据块并导出为本地 Dump 文件。',
      whenToUse: '完整备份 ISO15693 标签内容时使用。',
    ),
    'hf 15 rdbl': CommandGuide(
      summary: '读取 ISO15693 标签的指定单个数据块内容。',
      whenToUse: '检查 15693 标签中某块数据或锁定位状态时使用。',
    ),
    'hf 15 wrbl': CommandGuide(
      summary: '向 ISO15693 标签的指定单个数据块写入十六进制数据。',
      whenToUse: '修改 15693 标签特定数据块内容时使用。',
      riskWarning: '会直接覆写标签数据块，若该块已被硬件锁定则写入失败。',
    ),
    'hf 15 rdmulti': CommandGuide(
      summary: '使用 Read Multiple Blocks 指令连续读取 ISO15693 标签的多个相邻数据块。',
      whenToUse: '批量读取一段连续块数据以提高读取效率时使用。',
    ),
    'hf 15 restore': CommandGuide(
      summary: '将本地 Dump 文件逐块写回目标 ISO15693 标签。',
      whenToUse: '将已备份的 15693 标签数据恢复至空白可写标签时使用。',
      riskWarning: '会覆写目标标签全部未锁定数据块。',
    ),
    'hf 15 sniff': CommandGuide(
      summary: '被动监听 ISO15693 读卡器与标签之间的通信数据。',
      whenToUse: '分析 15693 读卡器的寻卡、读写或密码认证过程时使用。',
    ),
    'hf 15 raw': CommandGuide(
      summary: '向 ISO15693 标签发送原始自定义指令帧（可选自动计算 CRC16）。',
      whenToUse: '测试厂商扩展指令或底层协议帧时使用。',
    ),
    'hf 15 sim': CommandGuide(
      summary: '使用指定 UID 模拟一张 ISO15693 标签。',
      whenToUse: '测试 ISO15693 读卡器的识别与防冲突逻辑时使用。',
    ),
    'hf 15 csetuid': CommandGuide(
      summary: '改写支持后门指令的 ISO15693 Magic Card 的 8 字节 UID。',
      whenToUse: '向可改 UID 的 15693 专用空白卡写入目标 UID 时使用。',
      riskWarning: '仅适用于支持 UID 改写的 15693 Magic Card，操作会直接修改卡号。',
    ),
    'hf mfu info': CommandGuide(
      summary: '读取 Mifare Ultralight / NTAG（213/215/216）芯片型号、版本、签名与密码保护配置。',
      whenToUse: '识别 NFC 贴纸、单程票或 Amiibo 等 Type 2 标签的详细规格时使用。',
    ),
    'hf mfu dump': CommandGuide(
      summary: '读取 Mifare Ultralight / NTAG 全部页（Page）数据并导出保存为本地文件。',
      whenToUse: '完整备份 NTAG213/215/216 或 Ultralight 卡片数据时使用。',
    ),
    'hf mfu rdbl': CommandGuide(
      summary: '读取 Mifare Ultralight / NTAG 指定单个页（4 字节）的数据。',
      whenToUse: '核查特定页数据、计数器页或配置页（CFG0/CFG1）时使用。',
    ),
    'hf mfu wrbl': CommandGuide(
      summary: '向 Mifare Ultralight / NTAG 指定页写入 4 字节十六进制数据。',
      whenToUse: '修改特定页数据或配置密码保护参数时使用。',
      riskWarning: '错误修改锁定位（Lock Bytes）或配置页会导致标签永久只读或不可访问。',
    ),
    'hf mfu restore': CommandGuide(
      summary: '将本地 Ultralight / NTAG Dump 文件写回目标卡片（支持选择是否写入特殊配置页）。',
      whenToUse: '将备份的 NTAG / Ultralight 镜像恢复至空白可写标签时使用。',
      riskWarning: '会覆写目标标签的用户页，勾选特殊页选项时可能锁定标签。',
    ),
    'hf mfu ndefread': CommandGuide(
      summary: '读取并解码 Ultralight / NTAG 卡片中的 NDEF 格式数据记录。',
      whenToUse: '查看 NFC 贴纸内存储的网址、文本或名片信息时使用。',
    ),
    'hf mfu sim': CommandGuide(
      summary: '模拟一张 Mifare Ultralight 或 NTAG 标签（需先通过 eload 加载数据）。',
      whenToUse: '使用 Proxmark3 模拟 Type 2 NFC 标签与读卡器交互时使用。',
    ),
    'hf mfu pwdgen': CommandGuide(
      summary: '根据已知算法（如 Amiibo / 常见门禁派生规则）由 UID 计算 Ultralight / NTAG 32 位密码。',
      whenToUse: '分析基于 UID 派生密码的 NTAG / Ultralight 标签时使用。',
    ),
    'hf mfu cauth': CommandGuide(
      summary: '使用 16 字节 3DES 密钥对 Mifare Ultralight-C 卡片执行认证测试。',
      whenToUse: '验证 Ultralight-C 卡片的 3DES 认证密钥是否正确时使用。',
    ),
    'hf mfu otptear': CommandGuide(
      summary: '针对 Mifare Ultralight 的 OTP（一次性可编程）块执行 Tear-off 断电重置测试。',
      whenToUse: '研究 Ultralight 卡片 OTP 块抗断电撕裂特性时使用。',
      riskWarning: '高频断电测试可能造成目标卡片存储页永久损坏。',
    ),
    'hf mfdes info': CommandGuide(
      summary: '读取 Mifare DESFire（EV1/EV2/EV3）的硬件/软件版本、存储容量与密钥配置状态。',
      whenToUse: '识别高安全等级 DESFire 门禁卡或交通卡的代际与参数时使用。',
    ),
    'hf mfdes getuid': CommandGuide(
      summary: '认证后读取开启了 Random UID 机制的 DESFire 卡片的真实固定 UID。',
      whenToUse: '在已知密钥条件下获取启用了随机卡号的 DESFire 真实 UID 时使用。',
    ),
    'hf mfdes auth': CommandGuide(
      summary: '使用指定密钥（DES / 3DES / AES）与 DESFire 主应用或指定 AID 执行双向认证。',
      whenToUse: '验证 DESFire 密钥有效性或建立加密会话通道时使用。',
    ),
    'hf mfdes chk': CommandGuide(
      summary: '使用内置或自定义密钥字典检测 DESFire 卡片的默认密钥或弱密钥。',
      whenToUse: '排查 DESFire 卡片是否仍保留出厂默认全 0 密钥或常见字典密钥时使用。',
    ),
    'hf mfdes freemem': CommandGuide(
      summary: '查询 Mifare DESFire 卡片当前剩余可用 EEPROM 空间大小。',
      whenToUse: '评估 DESFire 卡片存储使用情况或在创建新应用前检查空间。',
    ),
    'hf mfdes getaids': CommandGuide(
      summary: '枚举 Mifare DESFire 卡片上已创建的全部应用标识符（AID）列表。',
      whenToUse: '分析 DESFire 卡片包含哪些应用分区时使用。',
    ),
    'hf mfdes lsfiles': CommandGuide(
      summary: '列出当前选定 DESFire 应用（AID）下的所有文件 ID、类型及访问权限。',
      whenToUse: '检查特定 DESFire 应用内部的数据文件与值文件结构时使用。',
    ),
    'hf mfdes formatpicc': CommandGuide(
      summary: '格式化整张 Mifare DESFire 卡片，清除所有应用与用户文件（需 PICC 主密钥）。',
      whenToUse: '在开发测试环境中重置 DESFire 卡片至空白状态时使用。',
      riskWarning: '会永久清除卡片上所有应用与数据，且不可恢复。',
    ),
    'hf iclass info': CommandGuide(
      summary: '读取 HID iClass / PicoPass 卡片的 CSN、配置块与加密类型（Standard / Elite）。',
      whenToUse: '识别 HID iClass 门禁卡规格及确认是否可进行字典验证或 Loclass 分析。',
    ),
    'hf iclass reader': CommandGuide(
      summary: '快速读取 HID iClass 卡片的 CSN 序列号与基础应用信息。',
      whenToUse: '确认卡片是否为 iClass 协议并读取卡号时使用。',
    ),
    'hf iclass dump': CommandGuide(
      summary: '使用已获取的认证密钥导出 HID iClass 卡片的全部存储块并保存为本地文件。',
      whenToUse: '完成 iClass 密钥校验后备份整卡数据时使用。',
    ),
    'hf iclass chk': CommandGuide(
      summary: '使用字典批量测试 HID iClass 卡片的认证密钥（Standard / Elite Key）。',
      whenToUse: '尝试验证 iClass 卡片是否使用已知标准密钥或常见行业密钥时使用。',
    ),
    'hf iclass rdbl': CommandGuide(
      summary: '使用指定密钥读取 HID iClass 卡片的单个数据块（8 字节）。',
      whenToUse: '检查 iClass 指定块（如配置块或凭证块）内容时使用。',
    ),
    'hf iclass wrbl': CommandGuide(
      summary: '使用指定密钥向 HID iClass 卡片的单个数据块写入 8 字节数据。',
      whenToUse: '修改 iClass 卡片特定块内容时使用。',
      riskWarning: '直接改写卡片块数据，写入配置块或密钥块时请务必核对内容。',
    ),
    'hf iclass restore': CommandGuide(
      summary: '将本地 iClass Dump 文件按密钥写回目标 iClass 卡片。',
      whenToUse: '将已备份的 iClass 镜像恢复到可写目标卡时使用。',
      riskWarning: '会覆写目标 iClass 卡片的数据区，操作不可逆。',
    ),
    'hf iclass sniff': CommandGuide(
      summary: '被动监听 iClass 读卡器与卡片之间的射频通信数据。',
      whenToUse: '配合 `hf iclass lookup` 或协议分析工具提取认证交互记录。',
    ),
    'hf iclass loclass': CommandGuide(
      summary: '对采集到的 iClass 读卡器认证追踪数据执行离线 Loclass 密钥恢复算法。',
      whenToUse: '在已通过模拟模式收集足够读卡器响应后，离线恢复 Elite 密钥时使用。',
    ),
    'hf iclass sim': CommandGuide(
      summary: '模拟 HID iClass 卡片（支持常规卡模拟及用于收集读卡器密钥的模拟模式）。',
      whenToUse: '验证 iClass 镜像或配合 Loclass 流程向读卡器采集认证数据时使用。',
    ),
    'hf felica info': CommandGuide(
      summary: '读取 Sony FeliCa 卡片的 IDm、PMm 与系统代码（System Code）。',
      whenToUse: '识别日本交通卡（Suica / PASMO）、八达通及部分手机 NFC FeliCa 应用时使用。',
    ),
    'hf felica reader': CommandGuide(
      summary: '轮询读取 FeliCa 卡片的 IDm 与 PMm 标识信息。',
      whenToUse: '快速确认 FeliCa 卡片响应状态与卡号时使用。',
    ),
    'hf felica dump': CommandGuide(
      summary: '读取 FeliCa 卡片中所有无需认证的公开服务数据块并保存。',
      whenToUse: '备份 FeliCa 卡片的公开记录区（如乘车流水、余额信息）时使用。',
    ),
    'hf felica rdbl': CommandGuide(
      summary: '读取 FeliCa 卡片指定服务码（Service Code）下的无需认证数据块。',
      whenToUse: '定点读取 FeliCa 特定服务的数据块内容时使用。',
    ),
    'hf felica sniff': CommandGuide(
      summary: '被动监听 FeliCa 读卡器与卡片之间的通信帧并存入缓冲区。',
      whenToUse: '抓包分析 FeliCa 设备的读写指令序列时使用。',
    ),
    'hf topaz info': CommandGuide(
      summary: '读取 NFC Forum Type 1（Topaz / Jewel）标签的 UID 与头部 ROM 信息。',
      whenToUse: '识别老式 Type 1 协议 NFC 标签时使用。',
    ),
    'hf topaz dump': CommandGuide(
      summary: '读取并保存 Topaz 标签的全部存储区数据。',
      whenToUse: '备份 Type 1 Topaz 标签完整内容时使用。',
    ),
    'hf legic info': CommandGuide(
      summary: '读取 Legic Prime / Advant 门禁卡的 UID、芯片型号与分段头信息。',
      whenToUse: '识别工业门禁或考勤系统中使用的 Legic 协议卡片时使用。',
    ),
    'hf legic dump': CommandGuide(
      summary: '导出 Legic Prime 卡片的全部存储区内容并保存为本地文件。',
      whenToUse: '备份 Legic 卡片数据以便离线分析或模拟时使用。',
    ),
    'hf fudan reader': CommandGuide(
      summary: '识别复旦微（Fudan）兼容高频标签并读取基础标识信息。',
      whenToUse: '读取采用复旦专用协议扩展的高频标签时使用。',
    ),
    'emv scan': CommandGuide(
      summary: '扫描非接触式 EMV 银行卡的公开应用信息（AID、卡号掩码、有效期与交易日志）。',
      whenToUse: '分析支持闪付 / PayWave / PayPass 的 EMV 卡片公开结构时使用。',
    ),
    'emv exec': CommandGuide(
      summary: '按指定交易流程（MSD / qVSDC / VSDC）与 EMV 卡片执行完整应用选择与记录读取。',
      whenToUse: '深度分析 EMV 卡片的 GPO、AFL 记录及应用加密数据交互时使用。',
    ),

    // =========================================================================
    // 4. LF 125kHz 低频协议：EM / HID / T55xx / Indala / AWID / ioProx / Hitag（48 条）
    // =========================================================================
    'lf search': CommandGuide(
      summary: '采集低频射频波形并自动尝试全部内置解调器（EM410x、HID、Indala、AWID、T55xx 等）。',
      whenToUse: '识别未知 125kHz 低频门禁卡或钥匙扣时的首选诊断命令。',
    ),
    'lf tune': CommandGuide(
      summary: '实时监测 125kHz / 134kHz 低频天线电压，辅助定位标签与天线的最佳耦合位置。',
      whenToUse: '读卡信号较弱或调试玻璃管/迷你钥匙扣标签位置时使用。',
    ),
    'lf read': CommandGuide(
      summary: '开启低频载波并采集原始模拟采样波形至设备内存（BigBuf）。',
      whenToUse: '需要配合 `data plot` 或手动解调命令对未知/非标低频卡片进行波形分析时使用。',
    ),
    'lf sniff': CommandGuide(
      summary: '关闭本地载波，被动监听外部低频读卡器与标签之间的原始电磁场信号。',
      whenToUse: '捕获外部低频读卡器载波频率或分析双向交互型低频卡（如 Hitag）通信时使用。',
    ),
    'lf em 410x reader': CommandGuide(
      summary: '读取 EM410x（EM4100/4102）低频 ID 卡，输出 40-bit 原始卡号及常见 Wiegand 换算格式。',
      whenToUse: '确认常规 125kHz ID 门禁卡的卡号与编码格式时使用。',
    ),
    'lf em 410x clone': CommandGuide(
      summary: '将指定 EM410x 卡号写入 T55x7 / Q5 / EM4305 等可写低频芯片。',
      whenToUse: '将已读取的 EM410x ID 卡号写入空白 T5577 卡片以完成复制。',
      riskWarning: '会覆写目标 T55x7 / EM4305 芯片的 Block 0 配置与数据块。',
    ),
    'lf em 410x sim': CommandGuide(
      summary: '使用 Proxmark3 模拟指定卡号的 EM410x 低频标签。',
      whenToUse: '无空白卡时直接测试门禁读卡器对目标 EM410x 卡号的响应。',
    ),
    'lf em 410x demod': CommandGuide(
      summary: '对已采集在内存缓冲区中的低频波形尝试按 EM410x 协议进行离线解调。',
      whenToUse: '在 `lf read` 或加载本地波形文件后手动解码 EM410x 数据时使用。',
    ),
    'lf em 410x watch': CommandGuide(
      summary: '进入连续监听模式，实时打印靠近天线的每一张 EM410x 卡片卡号。',
      whenToUse: '批量盘点或连续读取多张 EM410x 低频卡时使用。',
    ),
    'lf em 4x05 info': CommandGuide(
      summary: '读取 EM4205 / EM4305 / EM4469 可写低频芯片的配置字与保护状态。',
      whenToUse: '确认目标低频可写卡是否为 EM4x05 系列并检查其密码保护位时使用。',
    ),
    'lf em 4x05 dump': CommandGuide(
      summary: '读取 EM4x05 芯片的全部存储字（Word）并导出保存。',
      whenToUse: '备份 EM4305 芯片内部原始配置与数据时使用。',
    ),
    'lf em 4x05 read': CommandGuide(
      summary: '读取 EM4x05 芯片中指定地址的单个数据字（32-bit）。',
      whenToUse: '查看 EM4305 特定地址配置字或卡号数据时使用。',
    ),
    'lf em 4x05 write': CommandGuide(
      summary: '向 EM4x05 芯片指定地址写入 32-bit 十六进制数据字。',
      whenToUse: '手动配置 EM4305 芯片寄存器或数据区时使用。',
      riskWarning: '错误写入配置字（Word 4）或锁定位可能导致 EM4305 无法再次读写。',
    ),
    'lf em 4x05 wipe': CommandGuide(
      summary: '清空 EM4x05 芯片的用户数据并恢复默认配置字。',
      whenToUse: '重置已有数据的 EM4305 可写卡时使用。',
      riskWarning: '会清除 EM4x05 芯片原有全部数据，操作不可恢复。',
    ),
    'lf em 4x05 chk': CommandGuide(
      summary: '使用密码字典校验带密码保护的 EM4x05 芯片访问密码。',
      whenToUse: '遇到启用了密码锁定的 EM4305 卡片时尝试验证密码。',
    ),
    'lf hid reader': CommandGuide(
      summary: '读取 HID Prox（26-bit / 37-bit 等）低频门禁卡，解析 Facility Code（FC）与 Card Number（CN）。',
      whenToUse: '识别商用楼宇常见的 HID Prox 低频门禁卡时使用。',
    ),
    'lf hid clone': CommandGuide(
      summary: '将指定 HID Prox 原始 Hex 或 FC/CN 编码写入 T55x7 / Q5 可写低频卡。',
      whenToUse: '将 HID Prox 门禁卡数据写入 T5577 空白卡时使用。',
      riskWarning: '会覆写目标 T55x7 卡片原有配置与全部数据块。',
    ),
    'lf hid sim': CommandGuide(
      summary: '使用 Proxmark3 模拟指定原始编码或 FC/CN 的 HID Prox 低频卡片。',
      whenToUse: '在未写入实体卡前验证 HID Prox 编码在门禁读卡器上的有效性。',
    ),
    'lf hid demod': CommandGuide(
      summary: '对当前采样缓冲区中的低频波形执行 HID Prox FSK 离线解调。',
      whenToUse: '针对信号微弱的 HID 卡片先采样再离线分析解码时使用。',
    ),
    'lf hid watch': CommandGuide(
      summary: '持续轮询模式，实时解码并打印靠近天线的 HID Prox 卡片信息。',
      whenToUse: '批量读取多张 HID Prox 门禁卡时使用。',
    ),
    'lf indala reader': CommandGuide(
      summary: '读取 Motorola Indala PSK 低频门禁卡，输出原始位流与解码后的卡号。',
      whenToUse: '识别采用 Indala 协议的 125kHz 门禁卡时使用。',
    ),
    'lf indala clone': CommandGuide(
      summary: '将 Indala 原始编码写入 T55x7 / Q5 低频可写卡。',
      whenToUse: '将已读取的 Indala 门禁卡写入 T5577 空白卡时使用。',
      riskWarning: '会覆写目标 T55x7 卡片的配置块与数据块。',
    ),
    'lf indala sim': CommandGuide(
      summary: '使用 Proxmark3 模拟指定的 Indala PSK 低频门禁卡。',
      whenToUse: '测试 Indala 读卡器响应或验证解码结果时使用。',
    ),
    'lf t55xx detect': CommandGuide(
      summary: '探测天线上的芯片是否为 T55x7 / T5557，并识别其当前的调制方式与位率配置。',
      whenToUse: '在执行 T55xx 读写或转储前，先确认芯片状态与当前配置块参数。',
    ),
    'lf t55xx info': CommandGuide(
      summary: '解析 T55x7 Block 0 配置块，详细输出调制模式、数据率、最大块数及密码位状态。',
      whenToUse: '分析 T5577 当前模拟的协议参数或排查写入失败原因时使用。',
    ),
    'lf t55xx dump': CommandGuide(
      summary: '读取 T55x7 芯片 Page 0 与 Page 1 的全部数据块并打印或导出。',
      whenToUse: '完整备份 T5577 芯片的底层配置与存储区内容时使用。',
    ),
    'lf t55xx read': CommandGuide(
      summary: '读取 T55x7 指定块号的 32-bit 十六进制数据（可选带密码访问）。',
      whenToUse: '单独查看 T5577 的配置块（Block 0）或某个数据块内容时使用。',
    ),
    'lf t55xx write': CommandGuide(
      summary: '向 T55x7 指定块写入 32-bit 十六进制数据。',
      whenToUse: '手动构造或修改 T5577 底层配置块与数据块时使用。',
      riskWarning: '错误写入 Block 0（如误置密码位或非法位率）可能导致卡片无法被常规指令探测。',
    ),
    'lf t55xx wipe': CommandGuide(
      summary: '将 T55x7 全部数据块清零并恢复为标准出厂配置块（000880E0）。',
      whenToUse: '重置被写入异常配置或需要重新利用的 T5577 卡片时使用。',
      riskWarning: '会清空卡片全部数据与配置，操作不可撤销。',
    ),
    'lf t55xx chk': CommandGuide(
      summary: '使用常见密码字典校验已启用密码保护的 T55x7 芯片访问密码。',
      whenToUse: 'T5577 被设置了 32-bit 写入密码且无法直接擦写时，尝试验证已知密码。',
    ),
    'lf t55xx protect': CommandGuide(
      summary: '为 T55x7 芯片配置 32-bit 访问密码，防止未经授权的读取或覆写。',
      whenToUse: '需要为写入完成的 T5577 卡片启用密码保护时使用。',
      riskWarning: '请妥善记录所设密码，遗忘后将无法直接修改该 T5577 卡片。',
    ),
    'lf t55xx recoverpw': CommandGuide(
      summary: '针对因写入中断导致异常锁定的 T55x7，尝试常见半写入模式恢复密码访问。',
      whenToUse: 'T5577 在写入密码过程中断电或通信中断导致变砖时尝试抢救。',
    ),
    'lf awid reader': CommandGuide(
      summary: '读取 AWID Prox 低频门禁卡并解析 Facility Code 与卡号。',
      whenToUse: '识别采用 AWID 协议的 125kHz 门禁卡时使用。',
    ),
    'lf awid clone': CommandGuide(
      summary: '将 AWID Prox 卡号编码写入 T55x7 / Q5 / EM4305 可写低频卡。',
      whenToUse: '将 AWID 门禁卡数据写入空白低频可写卡时使用。',
      riskWarning: '会覆写目标低频可写卡原有数据。',
    ),
    'lf awid sim': CommandGuide(
      summary: '使用 Proxmark3 模拟指定 Facility Code 与卡号的 AWID Prox 标签。',
      whenToUse: '验证 AWID 读卡器对目标卡号的识别情况时使用。',
    ),
    'lf io reader': CommandGuide(
      summary: '读取 Kantech ioProx（XSF）低频门禁卡并输出卡号与版本信息。',
      whenToUse: '识别 ioProx 协议门禁卡时使用。',
    ),
    'lf io clone': CommandGuide(
      summary: '将 ioProx 门禁卡编码写入 T55x7 / Q5 可写低频卡。',
      whenToUse: '将 ioProx 门禁卡数据写入空白 T5577 卡片时使用。',
      riskWarning: '会覆写目标低频可写卡原有数据。',
    ),
    'lf io sim': CommandGuide(
      summary: '使用 Proxmark3 模拟指定编码的 ioProx 低频门禁卡。',
      whenToUse: '测试 ioProx 读卡器响应时使用。',
    ),
    'lf hitag info': CommandGuide(
      summary: '识别 NXP Hitag 1 / Hitag 2 / Hitag S 加密低频芯片并输出 UID 与配置页信息。',
      whenToUse: '识别汽车防盗芯片或加密型 125kHz 门禁卡（Hitag 系列）时使用。',
    ),
    'lf hitag reader': CommandGuide(
      summary: '读取 Hitag 2 / Hitag S 芯片的公开页或使用密码读取加密页数据。',
      whenToUse: '获取 Hitag 芯片存储页内容时使用。',
    ),
    'lf hitag dump': CommandGuide(
      summary: '导出 Hitag 芯片的全部可读页数据并保存为本地文件。',
      whenToUse: '备份 Hitag 芯片完整数据时使用。',
    ),
    'lf hitag chk': CommandGuide(
      summary: '使用字典测试 Hitag 2 芯片的 32-bit 认证密码。',
      whenToUse: '尝试验证 Hitag 2 芯片是否使用默认或常见密码时使用。',
    ),

    // =========================================================================
    // 5. 波形分析、Trace 抓包、片上存储与校验工具（19 条）
    // =========================================================================
    'data plot': CommandGuide(
      summary: '打开官方波形绘图窗口，可视化查看当前缓冲区中的低频模拟采样波形。',
      whenToUse: '人工分析未知低频协议的调制方式（ASK / FSK / PSK）、时钟周期与位宽时使用。',
    ),
    'data hide': CommandGuide(
      summary: '关闭当前打开的波形绘图窗口。',
      whenToUse: '波形分析完毕后隐藏官方独立的 Plot 窗口。',
    ),
    'data load': CommandGuide(
      summary: '将本地保存的波形采样文件（.pm3）重新加载到内存缓冲区。',
      whenToUse: '离线复现历史低频采样数据并重新尝试解调时使用。',
    ),
    'data save': CommandGuide(
      summary: '将当前内存缓冲区中的原始采样波形保存为本地文件（.pm3）。',
      whenToUse: '留存疑难低频卡片的原始射频采样供后续离线研究时使用。',
    ),
    'data samples': CommandGuide(
      summary: '从 Proxmark3 硬件 BigBuf 内存下载指定长度的原始低频采样点到上位机缓冲区。',
      whenToUse: '执行 `lf read` 或 `lf sniff` 后，将数据拉取到上位机进行绘图或解调。',
    ),
    'data autocorr': CommandGuide(
      summary: '对当前低频波形缓冲区执行自相关运算，用于定位重复帧周期长度。',
      whenToUse: '面对未知低频卡波形时，快速测算单帧数据的位长与重复周期。',
    ),
    'trace list': CommandGuide(
      summary: '按指定协议类型（14a / 14b / mf / 15 / iclass / 7816 等）解码并打印通信追踪日志。',
      whenToUse: '完成任意 Sniff 抓包或读卡交互后，查看带时间戳与校验标记的协议帧详情。',
    ),
    'trace load': CommandGuide(
      summary: '从本地 .trace 文件加载历史抓包记录至客户端缓冲区。',
      whenToUse: '离线打开历史抓包文件并使用 `trace list` 重新解析时使用。',
    ),
    'trace save': CommandGuide(
      summary: '将当前缓冲区中的射频通信追踪记录导出保存为本地 .trace 文件。',
      whenToUse: '归档抓包数据以便分享或在后续会话中离线分析时使用。',
    ),
    'mem info': CommandGuide(
      summary: '查询 Proxmark3 RDV4 扩展 SPI Flash 存储器的芯片型号、容量与签名状态。',
      whenToUse: '使用 RDV4 硬件时确认片上 Flash 是否可用及空间状态。',
    ),
    'mem load': CommandGuide(
      summary: '将本地字典文件或固件数据写入 Proxmark3 RDV4 片上 SPI Flash 指定分区。',
      whenToUse: '向 RDV4 片上存储更新默认密钥字典（如 Mifare / iClass / T55xx 字典）时使用。',
    ),
    'mem save': CommandGuide(
      summary: '将 Proxmark3 RDV4 片上 SPI Flash 中指定偏移的数据导出到本地文件。',
      whenToUse: '备份 RDV4 片上存储的独立模式（Standalone）捕获记录或字典时使用。',
    ),
    'mem wipe': CommandGuide(
      summary: '擦除 Proxmark3 RDV4 片上 SPI Flash 的指定扇区或全部存储空间。',
      whenToUse: '清空 RDV4 片上 Flash 缓存或重新初始化字典分区时使用。',
      riskWarning: '会清除片上 Flash 中已上传的字典与独立模式数据。',
    ),
    'analyse crc': CommandGuide(
      summary: '针对给定十六进制字节序列计算常见 RFID 协议的 CRC（CRC16-A / B / 15693 / Legic 等）。',
      whenToUse: '手动构造 Raw 射频帧或校验数据块完整性时计算校验和。',
    ),
    'analyse lcr': CommandGuide(
      summary: '计算十六进制字节序列的纵向冗余校验（LRC / XOR 异或校验，如 UID BCC）。',
      whenToUse: '手动修改 Block 0 时核对 4 字节 UID 对应的 BCC 校验字节。',
    ),
    'analyse hid': CommandGuide(
      summary: '离线解析 HID Prox 原始十六进制编码，拆解其位长、Facility Code 与 Card Number。',
      whenToUse: '无需连卡，直接将已知的 HID Hex 字符串转换为可读卡号参数时使用。',
    ),
    'wiegand decode': CommandGuide(
      summary: '将原始十六进制位流按全部已知 Wiegand 格式（26/34/35/37-bit 等）离线解码。',
      whenToUse: '分析门禁卡的 Wiegand 原始位流并反推 Facility Code 与 Card Number 时使用。',
    ),
    'wiegand encode': CommandGuide(
      summary: '根据指定的 Wiegand 格式、Facility Code 与 Card Number 生成标准原始位流。',
      whenToUse: '在克隆或模拟低频门禁卡前，按目标格式生成待写入的原始编码。',
    ),
    'smart info': CommandGuide(
      summary: '读取接触式智能卡（ISO7816，需 RDV4 接触式模块）的 ATR 复位应答与协议参数。',
      whenToUse: '在 Proxmark3 RDV4 上检测接触式 SIM / 银行芯片卡时使用。',
    ),
  };
}
