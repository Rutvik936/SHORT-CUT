extends RefCounted

const ACTION := &"haveli_recite"
const VERSE_SECONDS := 7.0
const STOP_AT := 36
const DOHA_SECONDS := 9.0
const CLOSING_DOHA := "पवनतनय संकट हरन मंगल मूरति रूप ।\nराम लखन सीता सहित हृदय बसहु सुर भूप ॥"
const VERSES := [
	"जय हनुमान ज्ञान गुन सागर ।\nजय कपीस तिहुँ लोक उजागर ॥",
	"राम दूत अतुलित बल धामा ।\nअंजनिपुत्र पवनसुत नामा ॥",
	"महाबीर बिक्रम बजरंगी ।\nकुमति निवार सुमति के संगी ॥",
	"कंचन बरन बिराज सुबेसा ।\nकानन कुंडल कुंचित केसा ॥",
	"हाथ बज्र औ ध्वजा बिराजै ।\nकाँधे मूँज जनेऊ साजै ॥",
	"संकर सुवन केसरीनंदन ।\nतेज प्रताप महा जग बंदन ॥",
	"विद्यावान गुनी अति चातुर ।\nराम काज करिबे को आतुर ॥",
	"प्रभु चरित्र सुनिबे को रसिया ।\nराम लखन सीता मन बसिया ॥",
	"सूक्ष्म रूप धरि सियहिं दिखावा ।\nबिकट रूप धरि लंक जरावा ॥",
	"भीम रूप धरि असुर सँहारे ।\nरामचंद्र के काज सँवारे ॥",
	"लाय सजीवन लखन जियाये ।\nश्रीरघुबीर हरषि उर लाये ॥",
	"रघुपति कीन्ही बहुत बड़ाई ।\nतुम मम प्रिय भरतहि सम भाई ॥",
	"सहस बदन तुम्हरो जस गावैं ।\nअस कहि श्रीपति कंठ लगावैं ॥",
	"सनकादिक ब्रह्मादि मुनीसा ।\nनारद सारद सहित अहीसा ॥",
	"जम कुबेर दिगपाल जहाँ ते ।\nकबि कोबिद कहि सके कहाँ ते ॥",
	"तुम उपकार सुग्रीवहिं कीन्हा ।\nराम मिलाय राज पद दीन्हा ॥",
	"तुम्हरो मंत्र बिभीषन माना ।\nलंकेस्वर भए सब जग जाना ॥",
	"जुग सहस्र जोजन पर भानू ।\nलील्यो ताहि मधुर फल जानू ॥",
	"प्रभु मुद्रिका मेलि मुख माहीं ।\nजलधि लाँघि गये अचरज नाहीं ॥",
	"दुर्गम काज जगत के जेते ।\nसुगम अनुग्रह तुम्हरे तेते ॥",
	"राम दुआरे तुम रखवारे ।\nहोत न आज्ञा बिनु पैसारे ॥",
	"सब सुख लहै तुम्हारी सरना ।\nतुम रच्छक काहू को डर ना ॥",
	"आपन तेज संहारो आपै ।\nतीनों लोक हाँक तें काँपै ॥",
	"भूत पिसाच निकट नहिं आवै ।\nमहाबीर जब नाम सुनावै ॥",
	"नासै रोग हरै सब पीरा ।\nजपत निरंतर हनुमत बीरा ॥",
	"संकट तें हनुमान छुड़ावै ।\nमन क्रम बचन ध्यान जो लावै ॥",
	"सब पर राम तपस्वी राजा ।\nतिन के काज सकल तुम साजा ॥",
	"और मनोरथ जो कोई लावै ।\nसोई अमित जीवन फल पावै ॥",
	"चारों जुग परताप तुम्हारा ।\nहै परसिद्ध जगत उजियारा ॥",
	"साधु संत के तुम रखवारे ।\nअसुर निकंदन राम दुलारे ॥",
	"अष्ट सिद्धि नौ निधि के दाता ।\nअस बर दीन जानकी माता ॥",
	"राम रसायन तुम्हरे पासा ।\nसदा रहो रघुपति के दासा ॥",
	"तुम्हरे भजन राम को पावै ।\nजनम जनम के दुख बिसरावै ॥",
	"अंत काल रघुबर पुर जाई ।\nजहाँ जन्म हरिभक्त कहाई ॥",
	"और देवता चित्त न धरई ।\nहनुमत सेई सर्ब सुख करई ॥",
	"संकट कटै मिटै सब पीरा ॥\nजो सुमिरै हनुमत बलबीरा ॥",
	"जै जै जै हनुमान गोसाईं ।\nकृपा करहु गुरु देव की नाईं ॥",
	"जो सत बार पाठ कर कोई ।\nछूटहि बंदि महा सुख होई ॥",
	"जो यह पढ़ै हनुमान चलीसा ।\nहोय सिद्धि साखी गौरीसा ॥",
	"तुलसीदास सदा हरि चेरा ।\nकीजै नाथ हृदय महँ डेरा ॥",
]

var completed := 1
var elapsed := 0.0
var interruption := 0.0
var doha_elapsed := 0.0
var closing_doha_completed := false


static func register_input() -> void:
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_R
		InputMap.action_add_event(ACTION, key)


func advance(delta: float, requested: bool, through := STOP_AT) -> bool:
	var available := maxf(0.0, delta - interruption)
	interruption = maxf(0.0, interruption - delta)
	if not requested or completed >= through:
		return false
	elapsed += available
	if elapsed + 0.000001 < VERSE_SECONDS:
		return false
	completed += 1
	elapsed = 0.0 if completed in [12, 24, through] else maxf(0.0, elapsed - VERSE_SECONDS)
	return true


func text(through := STOP_AT) -> String:
	return VERSES[completed] if completed < through else ""


func advance_closing_doha(delta: float, requested: bool) -> bool:
	if not requested or completed != 40 or closing_doha_completed:
		return false
	doha_elapsed = minf(DOHA_SECONDS, doha_elapsed + delta)
	if doha_elapsed + 0.000001 < DOHA_SECONDS:
		return false
	doha_elapsed = DOHA_SECONDS
	closing_doha_completed = true
	return true


func restore(count: int) -> void:
	completed = clampi(count, 1, STOP_AT)
	elapsed = 0.0
	interruption = 0.0
	doha_elapsed = 0.0
	closing_doha_completed = false
