import UIKit

/// 仿 iOS 原生 emoji 鍵盤:橫向捲動、分類標題、底部分類列、最近使用。
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var onInsert: ((String) -> Void)?
    var onDelete: (() -> Void)?
    var onABC: (() -> Void)?

    private struct Cat { let title: String; let symbol: String; var items: [String] }
    private var cats: [Cat] = []
    private var selected = 0
    private let titleLabel = UILabel()
    private let layout = PagedEmojiLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private var catButtons: [UIButton] = []
    private let bar = UIStackView()
    private var delTimer: Timer?
    private let recentsKey = "jk.recentEmoji"

    private static func chars(_ s: String) -> [String] { s.map { String($0) } }

    private static let base: [Cat] = [
        Cat(title: "SMILEYS & PEOPLE", symbol: "face.smiling", items: chars("😀😃😄😁😆😅🤣😂🙂🙃😉😊😇🥰😍🤩😘😗😚😙🥲😋😛😜🤪😝🤑🤗🤭🤫🤔🤐🤨😐😑😶😏😒🙄😬🤥😌😔😪🤤😴😷🤒🤕🤢🤮🤧🥵🥶🥴😵🤯🤠🥳🥸😎🤓🧐😕😟🙁☹️😮😯😲😳🥺😦😧😨😰😥😢😭😱😖😣😞😓😩😫🥱😤😡😠🤬😈👿💀☠️💩🤡👹👺👻👽👾🤖😺😸😹😻😼😽🙀😿😾🙈🙉🙊💋💌💘💝💖💗💓💞💕💟❣️💔❤️🧡💛💚💙💜🤎🖤🤍💯💢💥💫💦💨🕳️💬💭💤👋🤚🖐️✋🖖👌🤌🤏✌️🤞🤟🤘🤙👈👉👆🖕👇☝️👍👎✊👊🤛🤜👏🙌👐🤲🤝🙏✍️💅🤳💪🦾🦵🦶👂👃🧠👀👁️👅👄👶🧒👦👧🧑👱👨👩🧓👴👵🙍🙎🙅🙆💁🙋🙇🤦🤷👮💂👷🤴👸👰🤵🦸🦹🧙🧚🧛🧜🧝🧞🧟💆💇🚶🏃💃🕺👯")),
        Cat(title: "ANIMALS & NATURE", symbol: "pawprint", items: chars("🐶🐱🐭🐹🐰🦊🐻🐼🐨🐯🦁🐮🐷🐸🐵🐔🐧🐦🐤🦆🦅🦉🦇🐺🐗🐴🦄🐝🐛🦋🐌🐞🐜🦟🦗🕷️🦂🐢🐍🦎🦖🦕🐙🦑🦐🦞🦀🐡🐠🐟🐬🐳🐋🦈🐊🐅🐆🦓🦍🐘🦛🦏🐪🐫🦒🦘🐃🐂🐄🐎🐖🐏🐑🦙🐐🦌🐕🐩🐈🐓🦃🦚🦜🦢🕊️🐇🦝🦨🦡🦫🐁🐀🐿️🦔🐾🐉🐲🌵🎄🌲🌳🌴🌱🌿☘️🍀🎍🎋🍃🍂🍁🍄🌾💐🌷🌹🥀🌺🌸🌼🌻🌞🌝🌛🌜🌚🌕🌖🌗🌘🌑🌒🌓🌔🌙🌎🌍🌏⭐🌟✨⚡☄️🔥🌪️🌈☀️🌤️⛅🌥️☁️🌦️🌧️⛈️🌩️🌨️❄️☃️⛄🌬️💧☔☂️🌊🌫️")),
        Cat(title: "FOOD & DRINK", symbol: "fork.knife", items: chars("🍏🍎🍐🍊🍋🍌🍉🍇🍓🫐🍈🍒🍑🥭🍍🥥🥝🍅🍆🥑🥦🥬🥒🌶️🌽🥕🧄🧅🥔🍠🥐🥯🍞🥖🥨🧀🥚🍳🧈🥞🧇🥓🥩🍗🍖🌭🍔🍟🍕🥪🥙🧆🌮🌯🥗🥘🥫🍝🍜🍲🍛🍣🍱🥟🍤🍙🍚🍘🍥🥠🥮🍢🍡🍧🍨🍦🥧🧁🍰🎂🍮🍭🍬🍫🍿🍩🍪🌰🥜🍯🥛🍼☕🍵🧃🥤🍶🍺🍻🥂🍷🥃🍸🍹🧉🍾🧊🥄🍴🍽️🥣🥡🥢🧂")),
        Cat(title: "ACTIVITY", symbol: "sportscourt", items: chars("⚽🏀🏈⚾🥎🎾🏐🏉🥏🎱🪀🏓🏸🏒🏑🥍🏏🥅⛳🪁🏹🎣🤿🥊🥋🎽🛹🛼🛷⛸️🥌🎿⛷️🏂🪂🏋️🤼🤸⛹️🤺🤾🏌️🏇🧘🏄🏊🤽🚣🧗🚵🚴🏆🥇🥈🥉🏅🎖️🏵️🎗️🎫🎟️🎪🤹🎭🩰🎨🎬🎤🎧🎼🎹🥁🎷🎺🎸🪕🎻🎲♟️🎯🎳🎮🎰🧩")),
        Cat(title: "TRAVEL & PLACES", symbol: "car", items: chars("🚗🚕🚙🚌🚎🏎️🚓🚑🚒🚐🚚🚛🚜🦯🦽🦼🛴🚲🛵🏍️🛺🚨🚔🚍🚘🚖🚡🚠🚟🚃🚋🚞🚝🚄🚅🚈🚂🚆🚇🚊🚉✈️🛫🛬🛩️💺🛰️🚀🛸🚁🛶⛵🚤🛥️🛳️⛴️🚢⚓⛽🚧🚦🚥🚏🗺️🗿🗽🗼🏰🏯🏟️🎡🎢🎠⛲⛱️🏖️🏝️🏜️🌋⛰️🏔️🗻🏕️⛺🏠🏡🏘️🏚️🏗️🏭🏢🏬🏣🏤🏥🏦🏨🏪🏫🏩💒🏛️⛪🕌🛕🕍⛩️🕋🌃🌄🌅🌆🌇🌉🌌🎑🏙️")),
        Cat(title: "OBJECTS", symbol: "lightbulb", items: chars("⌚📱📲💻⌨️🖥️🖨️🖱️🖲️🕹️💽💾💿📀📼📷📸📹🎥📽️🎞️📞☎️📟📠📺📻🎙️🎚️🎛️🧭⏱️⏲️⏰🕰️⌛⏳📡🔋🔌💡🔦🕯️🧯🛢️💸💵💴💶💷💰💳💎⚖️🧰🔧🔨⚒️🛠️⛏️🔩⚙️🧱⛓️🧲🔫💣🧨🪓🔪🗡️⚔️🛡️🚬⚰️⚱️🏺🔮📿🧿💈⚗️🔭🔬💊💉🩸🧬🦠🧫🧪🌡️🧹🧺🧻🚽🚰🚿🛁🛀🧼🪒🧽🧴🛎️🔑🗝️🚪🪑🛋️🛏️🛌🧸🖼️🛍️🛒🎁🎈🎏🎀🎊🎉🎎🏮🎐🧧✉️📩📨📧💌📥📤📦🏷️📪📫📬📭📮📯📜📃📄📑🧾📊📈📉🗒️🗓️📆📅🗑️📇🗃️🗳️🗄️📋📁📂🗂️🗞️📰📓📔📒📕📗📘📙📚📖🔖🧷🔗📎🖇️📐📏🧮📌📍✂️🖊️🖋️✒️🖌️🖍️📝✏️🔍🔎🔏🔐🔒🔓")),
        Cat(title: "SYMBOLS", symbol: "heart", items: chars("❤️🧡💛💚💙💜🖤🤍🤎💔❣️💕💞💓💗💖💘💝💟☮️✝️☪️🕉️☸️✡️🔯🕎☯️☦️🛐⛎♈♉♊♋♌♍♎♏♐♑♒♓🆔⚛️☢️☣️📴📳🆚💮🉐㊙️㊗️🅰️🅱️🆎🆑🅾️🆘❌⭕🛑⛔📛🚫💯💢♨️🚷🚯🚳🚱🔞📵🚭❗❕❓❔‼️⁉️🔅🔆〽️⚠️🚸🔱⚜️🔰♻️✅💹❇️✳️❎🌐💠🌀💤🏧🚾♿🅿️🛂🛃🛄🛅🚹🚺🚼🚻🚮🎦📶🔣ℹ️🔤🔡🔠🆖🆗🆙🆒🆕🆓0️⃣1️⃣2️⃣3️⃣4️⃣5️⃣6️⃣7️⃣8️⃣9️⃣🔟🔢#️⃣*️⃣⏏️▶️⏸️⏯️⏹️⏺️⏭️⏮️⏩⏪⏫⏬◀️🔼🔽➡️⬅️⬆️⬇️↗️↘️↙️↖️↕️↔️↪️↩️⤴️⤵️🔀🔁🔂🔄🔃🎵🎶➕➖➗✖️♾️💲💱™️©️®️〰️➰➿🔚🔙🔛🔝🔜✔️☑️🔘🔴🟠🟡🟢🔵🟣⚫⚪🟤🔺🔻🔸🔹🔶🔷🔳🔲▪️▫️◾◽◼️◻️🟥🟧🟨🟩🟦🟪⬛⬜🟫🔈🔇🔉🔊🔔🔕📣📢🗯️♠️♣️♥️♦️🃏🎴🀄")),
        Cat(title: "FLAGS", symbol: "flag", items: chars("🏁🚩🎌🏴🏳️🏳️‍🌈🏴‍☠️🇦🇺🇭🇰🇲🇴🇨🇳🇺🇸🇬🇧🇯🇵🇰🇷🇹🇼🇸🇬🇨🇦🇳🇿🇫🇷🇩🇪🇮🇹🇪🇸🇮🇳🇹🇭🇻🇳🇲🇾🇮🇩🇵🇭")),
    ]

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold); titleLabel.textColor = .secondaryLabel
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        grid.isPagingEnabled = true
        grid.backgroundColor = .clear; grid.showsHorizontalScrollIndicator = false
        grid.dataSource = self; grid.delegate = self; grid.delaysContentTouches = false
        grid.register(EmojiCell.self, forCellWithReuseIdentifier: "c")
        grid.translatesAutoresizingMaskIntoConstraints = false

        bar.axis = .horizontal; bar.distribution = .fillEqually; bar.alignment = .fill
        bar.translatesAutoresizingMaskIntoConstraints = false

        addSubview(titleLabel); addSubview(grid); addSubview(bar)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            grid.topAnchor.constraint(equalTo: topAnchor, constant: 26),
            grid.leadingAnchor.constraint(equalTo: leadingAnchor), grid.trailingAnchor.constraint(equalTo: trailingAnchor),
            grid.heightAnchor.constraint(equalToConstant: 188),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6), bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4), bar.heightAnchor.constraint(equalToConstant: 40),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    /// 每次顯示時重建(更新「最近使用」)
    func refresh() {
        cats = EmojiPanel.base
        let rec = UserDefaults.standard.stringArray(forKey: recentsKey) ?? []
        if !rec.isEmpty { cats.insert(Cat(title: "FREQUENTLY USED", symbol: "clock", items: rec), at: 0) }
        bar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        catButtons = []
        let abc = UIButton(type: .system); abc.setTitle("ABC", for: .normal)
        abc.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium); abc.tintColor = .label
        abc.addTarget(self, action: #selector(abcTap), for: .touchUpInside); bar.addArrangedSubview(abc)
        for (i, c) in cats.enumerated() {
            let b = UIButton(type: .system); b.tag = i
            b.setImage(UIImage(systemName: c.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17)), for: .normal)
            b.layer.cornerRadius = 8
            b.addTarget(self, action: #selector(catTap(_:)), for: .touchUpInside)
            catButtons.append(b); bar.addArrangedSubview(b)
        }
        let d = UIButton(type: .system)
        d.setImage(UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19)), for: .normal)
        d.tintColor = .label
        d.addTarget(self, action: #selector(delDown), for: .touchDown)
        d.addTarget(self, action: #selector(delUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        bar.addArrangedSubview(d)
        grid.reloadData(); grid.setContentOffset(.zero, animated: false)
        highlight(0)
    }

    private func highlight(_ i: Int) {
        guard i >= 0, i < cats.count else { return }
        selected = i; titleLabel.text = cats[i].title
        for (n, b) in catButtons.enumerated() {
            b.tintColor = n == i ? .label : .secondaryLabel
            b.backgroundColor = n == i ? UIColor.systemGray4 : .clear
        }
    }

    @objc private func abcTap() { onABC?() }
    @objc private func catTap(_ b: UIButton) {
        guard let a = layout.layoutAttributesForItem(at: IndexPath(item: 0, section: b.tag)) else { return }
        let maxX = max(0, grid.contentSize.width - grid.bounds.width)
        grid.setContentOffset(CGPoint(x: min(maxX, max(0, a.frame.minX)), y: 0), animated: true)
        highlight(b.tag)
    }
    @objc private func delDown() {
        onDelete?()
        delTimer?.invalidate()
        delTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.delTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in self?.onDelete?() }
        }
    }
    @objc private func delUp() { delTimer?.invalidate(); delTimer = nil }

    func scrollViewDidScroll(_ s: UIScrollView) {
        if let ip = grid.indexPathForItem(at: CGPoint(x: s.contentOffset.x + 20, y: 20)), ip.section != selected { highlight(ip.section) }
    }

    func numberOfSections(in _: UICollectionView) -> Int { cats.count }
    func collectionView(_: UICollectionView, numberOfItemsInSection s: Int) -> Int { cats[s].items.count }
    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "c", for: ip) as! EmojiCell
        c.label.text = cats[ip.section].items[ip.item]; return c
    }
    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        let e = cats[ip.section].items[ip.item]
        onInsert?(e)
        var rec = UserDefaults.standard.stringArray(forKey: recentsKey) ?? []
        rec.removeAll { $0 == e }; rec.insert(e, at: 0)
        UserDefaults.standard.set(Array(rec.prefix(32)), forKey: recentsKey)
        if let c = cv.cellForItem(at: ip) {
            UIView.animate(withDuration: 0.08, animations: { c.transform = CGAffineTransform(scaleX: 1.35, y: 1.35) }) { _ in
                UIView.animate(withDuration: 0.08) { c.transform = .identity }
            }
        }
    }
}

/// 每頁 7 列 x 4 行(行優先),每個分類由新一頁開始,橫向分頁掃動
final class PagedEmojiLayout: UICollectionViewLayout {
    static let cols = 7, rows = 4
    private var attrs: [IndexPath: UICollectionViewLayoutAttributes] = [:]
    private var width: CGFloat = 0, height: CGFloat = 0
    override var collectionViewContentSize: CGSize { CGSize(width: width, height: height) }
    override func prepare() {
        guard let cv = collectionView else { return }
        attrs = [:]
        let w = cv.bounds.width, h = cv.bounds.height
        let cw = w / CGFloat(Self.cols), ch = h / CGFloat(Self.rows), per = Self.cols * Self.rows
        var page = 0
        for sec in 0..<cv.numberOfSections {
            let n = cv.numberOfItems(inSection: sec)
            for i in 0..<n {
                let pg = page + i / per, k = i % per
                let a = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: sec))
                a.frame = CGRect(x: CGFloat(pg) * w + CGFloat(k % Self.cols) * cw, y: CGFloat(k / Self.cols) * ch, width: cw, height: ch)
                attrs[a.indexPath] = a
            }
            page += max(1, (n + per - 1) / per)
        }
        width = CGFloat(page) * w; height = h
    }
    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? { attrs.values.filter { $0.frame.intersects(rect) } }
    override func layoutAttributesForItem(at ip: IndexPath) -> UICollectionViewLayoutAttributes? { attrs[ip] }
    override func shouldInvalidateLayout(forBoundsChange b: CGRect) -> Bool { b.size != collectionView?.bounds.size }
}

private final class EmojiCell: UICollectionViewCell {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 38); label.textAlignment = .center
        label.frame = contentView.bounds; label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
}
