## Güçlendirme (perk) açıklamaları: tek kaynak (v1.2). Maç içi bildirim (Hud) ve Ayarlar > Nasıl Oynanır bunu okur.
## Değerler GameState sabitlerinden gelir; kural değişirse metin kendiliğinden doğru kalır.
class_name PerkInfo
extends RefCounted

const ORDER := ["range", "batch", "cache", "push", "firewall", "deploy", "hotfix"]


## {name, short, long, bad}: short maç içi bildirimde, long Nasıl Oynanır ekranında.
static func get_info(kind: String) -> Dictionary:
	match kind:
		"range":
			return {"name": "Range+ · Menzil", "bad": false,
				"short": "Bombanın patlaması 1 kare daha uzağa gider.",
				"long": "Bombanın patlama menzili 1 kare artar (en çok %d). Uzaktaki kutuları ve rakipleri vurursun." % GameState.MAX_RANGE}
		"batch":
			return {"name": "Batch+ · Bomba", "bad": false,
				"short": "Aynı anda 1 bomba daha koyabilirsin.",
				"long": "Aynı anda koyabileceğin bomba sayısı 1 artar (en çok %d). Zincirleme patlamalar kurmak kolaylaşır." % GameState.MAX_BOMBS}
		"cache":
			return {"name": "Cache · Hız", "bad": false,
				"short": "Daha hızlı yürürsün.",
				"long": "Yürüme hızın artar. Patlamadan kaçmak ve güçlendirmeleri önce kapmak için."}
		"push":
			return {"name": "Push · İtme", "bad": false,
				"short": "Bombaya doğru yürü: bomba kayıp gider.",
				"long": "Bir bombaya doğru yürüyünce onu iter, bomba bir engele çarpana kadar kayar. Bombayı rakibe yollayabilirsin."}
		"firewall":
			return {"name": "Firewall · Kalkan", "bad": false,
				"short": "Seni bir patlamadan bir kez korur.",
				"long": "Üzerindeyken bir patlamayı emer, sen elenmezsin; kalkan o anda biter. Sudden death sunucu kutusuna karşı korumaz."}
		"deploy":
			return {"name": "Deploy · Uzaktan", "bad": false,
				"short": "%d sn: bomban kendi patlamaz, Eylem tuşuyla patlat." % int(GameState.DEPLOY_TIME),
				"long": "%d saniye boyunca koyduğun bombaların fitili yanmaz; Eylem tuşuna (E, Sağ Shift, gamepad B ya da ekrandaki küçük düğme) basınca hepsi birden patlar. Süre bitince kendiliğinden patlarlar." % int(GameState.DEPLOY_TIME)}
		"hotfix":
			return {"name": "Hotfix · Kötü yama!", "bad": true,
				"short": "%d sn yön tuşların TERS çalışır." % int(GameState.HOTFIX_TIME),
				"long": "Kötü güçlendirme: %d saniye boyunca yukarı aşağıya, sol sağa döner. Kırmızı yama simgesinden uzak dur." % int(GameState.HOTFIX_TIME)}
	return {"name": kind, "short": "", "long": "", "bad": false}


static func icon_path(kind: String) -> String:
	return "res://assets/ui/icons/ico_%s.png" % kind
