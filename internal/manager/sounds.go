package manager

import (
	"slices"
	"strings"
	"unicode"
)

// folds are letters that are compared without their marks: what a keyboard or speech recognition leaves away.
var folds = func() map[rune]string {
	m := map[rune]string{'ß': "ss", 'æ': "ae", 'œ': "oe", 'þ': "th", 'й': "и", 'ё': "е", 'ї': "і", 'ў': "у",
		'أ': "ا", 'إ': "ا", 'آ': "ا", 'ى': "ي"}
	for _, l := range strings.Fields("aàáâãäåāăąǎạảấầẩẫậắằẳẵặ cçćĉċč dďđðḍ eèéêëēĕėęěẹẻẽếềểễệə gĝğġģǧ hĥħḥḩ iìíîïĩīĭįıǐỉị jĵ kķǩ lĺļľŀłḷ nñńņňŋṅṇ" +
		" oòóôõöøōŏőơǒọỏốồổỗộớờởỡợ rŕŗřṛ sśŝşšșṣ tţťŧțṭ uùúûüũūŭůűųưǔụủứừửữự wŵẁẃẅ yýÿŷỳỵỷỹ zźżžẓ") {
		r := []rune(l)
		for _, marked := range r[1:] {
			m[marked] = string(r[0])
		}
	}
	return m
}()

// fold makes a text small and takes the accents of Latin and the marks that people leave out in Arabic and Hebrew away.
// Marks that carry the vowel, as in Hindi, Tamil or Burmese, stay.
func fold(s string) string {
	s = strings.ToLower(s)
	if !strings.ContainsFunc(s, func(r rune) bool { return r >= 0x80 }) {
		return s
	}
	var b strings.Builder
	for _, r := range s {
		switch {
		case r < 0x80:
			b.WriteRune(r)
		case r >= 0x300 && r <= 0x36F, r >= 0x591 && r <= 0x5C7, r >= 0x64B && r <= 0x65F, r == 0x670, unicode.Is(unicode.Cf, r):
		default:
			if to, ok := folds[r]; ok {
				b.WriteString(to)
			} else {
				b.WriteRune(r)
			}
		}
	}
	return b.String()
}

// isWord says whether r is a part of a word: a letter, a digit, or a mark that belongs to a letter.
func isWord(r rune) bool { return unicode.IsLetter(r) || unicode.IsDigit(r) || unicode.IsMark(r) }

// plain gives a text as the words that a voice makes of it.
func plain(s string) string {
	return strings.Join(strings.FieldsFunc(fold(s), func(r rune) bool { return !isWord(r) }), " ")
}

// joined is plain without the gaps.
func joined(s string) string { return strings.ReplaceAll(plain(s), " ", "") }

// firstOf is the first name in a name, whole: Min-seo and Jean-Marie are one word.
func firstOf(display string) string {
	first, _, _ := strings.Cut(strings.TrimSpace(display), " ")
	return first
}

// soundOf gives roughly how English ears write a word: Rafael and Raphael, Jo and Joe, Linh and Lynn are the same.
func soundOf(word string) string {
	s := joined(word)
	if strings.ContainsFunc(s, func(r rune) bool { return r < 'a' || r > 'z' }) {
		return s
	}
	s = soundRules.Replace(s)
	var b []byte
	for i := range len(s) {
		if i > 0 && s[i] == s[i-1] {
			continue
		}
		b = append(b, s[i])
	}
	if n := len(b); n > 2 && (b[n-1] == 'h' || b[n-1] == 'e' && !strings.ContainsRune("aiou", rune(b[n-2]))) {
		b = b[:n-1]
	}
	return string(b)
}

var soundRules = strings.NewReplacer(
	"wr", "r", "ph", "f", "ck", "k", "ce", "se", "ci", "si", "cy", "si", "sch", "sh", "ch", "ch", "th", "t", "dh", "d", "c", "k", "qu", "kw", "q", "k", "x", "ks", "zh", "j", "wh", "w", "kh", "k", "z", "s",
	"ay", "e", "ai", "e", "ey", "e", "ei", "e", "ea", "i", "ee", "i", "ie", "i", "y", "i", "oe", "o", "oa", "o", "oo", "u", "ao", "au", "ow", "au", "ou", "au",
)

// heardAs is what speech recognition writes for a first name when it knows a more common word. Most come from saying every
// name with one voice of the game and reading what its recognition made of it, the others from English spellings. A name
// that sounds like its spelling needs no entry.
var heardAs = map[string]string{
	"Adaeze": "adaisy adiesa adaze", "Adebayo": "adeo", "Aiko": "ekel hako ico iko", "Aisha": "asia isa ayesha iesha", "Alejandra": "alahandra lajandra legendre alexandra",
	"Amadou": "amadu", "Amal": "amall themale", "Amara": "amirror", "Anahera": "annahara", "Anneke": "annik annika nek", "Anton": "antoine antyne",
	"Ayelet": "isla ilet ayalet", "Aylin": "island valen eileen", "Bakari": "bakery bekhari", "Beatriz": "beatrice", "Boaz": "bose", "Bongiwe": "bongya bongia bongiway",
	"Camila": "camilla", "Chiara": "kiara", "Chidi": "chitty cheedy", "Chioma": "kyomar kioma choma", "Citlali": "sivlali itlolly sitlali", "Daiva": "daiver dava",
	"Dalia": "dahlia", "Davit": "david", "Deniz": "denise", "Dewi": "dewey", "Dmitri": "dimitri", "Elif": "aleft aliv alif", "Emeka": "ameka", "Emine": "amine emina",
	"Emre": "amra imre emory", "Esi": "essie sc essy", "Eun-ji": "yunjai yunjay eunji unji", "Farhad": "farahead farhead", "Farida": "farada", "Gulnara": "governor",
	"Gwilym": "guillem willem william", "Hadiza": "hattieza", "Haoran": "heyoran", "Hinemoa": "hyangmoa hinamoa", "Ilse": "uils brazils ilsa else", "Imani": "amanny amani",
	"Irina": "arena", "Itumeleng": "igamelang", "Itzel": "itso hitzel", "Ivan": "yvonne evan", "Jamila": "jameela dumilla", "Javier": "heavier xavier",
	"Jelena": "yelena jolina", "Jian": "giant john", "Jiaying": "jaying", "Jiro": "jairo gyro giro", "Joana": "jonah joanna", "Kaito": "keto kaido kyto",
	"Kalina": "colina colleen kaleena", "Kamau": "kenna camau kimau", "Karim": "kareem karium", "Katarzyna": "cataruzina katarina", "Kaveh": "covey",
	"Kavita": "caveta cavida", "Khadija": "cottage cottageya kadija", "Khanh": "khan kahn", "Kim": "ken", "Kiran": "curran kieran karen", "Kofi": "coffee coffey",
	"Kwame": "quaim queen kwami", "Leif": "life sleeve leaf layf", "Leilani": "lelani illani", "Lihua": "leehue", "Linh": "win lynn lin", "Lucia": "lucian",
	"Magdalena": "magdona", "Maite": "maid mate mighty", "Malee": "molly", "Malia": "melia", "Marguerite": "margaret margry", "Mariam": "marion miriam marrium",
	"Mateo": "matteo", "Mehmet": "meetme mamet mehmed", "Mei": "may mae", "Meseret": "masterit mistra", "Mikael": "michel mchale michael", "Milena": "mana mylina",
	"Min-jun": "minchun menjan minjune", "Minh": "min", "Murad": "mirad", "Nao": "now", "Ngozi": "sangosi goesy", "Niamh": "neve neeve knee", "Nikhil": "nickhill nickel",
	"Nilufar": "nilifar", "Nnamdi": "nmd henambi namdi", "Noa": "noah", "Noemi": "naomi nomi", "Nomvula": "anambula", "Odile": "odo odahell", "Olumide": "alumheid allmy",
	"Priya": "preya", "Qiaolin": "kioli", "Quang": "kwang", "Quinn": "queen", "Rafael": "raphael", "Rajesh": "rajish", "Rania": "rainier", "Ravi": "revi",
	"Rizal": "rizzle", "Samir": "sameer sammer", "Seo-yeon": "sierraon clyon soyeon soyun", "Seun": "shawn shayoon", "Shan": "shehin sean",
	"Shirin": "sharon shireen", "Signe": "scene seen signa", "Siobhan": "siavon chivon shivon", "Sipho": "cipel saifo sifo", "Soledad": "soldit", "Sophea": "sophia",
	"Sunniva": "saniva saneva", "Svetlana": "cedlina selina", "Takumi": "takimi tacimi", "Tala": "tola", "Tenzin": "tensor", "Tevita": "taveta",
	"Thabo": "foulball stable tabo", "Thandiwe": "tandia tandy", "Thuy": "twee tweet", "Tuyet": "tieit thai", "Wangari": "wengari", "Wanjiru": "anjuru wanju",
	"Weiming": "wyoming", "Wen": "when in", "Wiremu": "wireman", "Ximena": "zimna zyamina jimena", "Xiomara": "zimera ciamera", "Yasmin": "yesman yasmond jasmine",
	"Yetunde": "yetand dekidiertend", "Yun": "yarn jan june", "Yusuf": "yousef youssef yousuf", "Zhen": "jen shin jan", "Zofia": "zophia sophia sofia sophie",
	"Zuri": "jewry",
}

// saidAs is how to write a first name so that an English voice says it nearly right. Every line was checked against the
// sounds that the voice makes of it; without them Yetunde is "yettund" and Wiremu "wire-moo". A name that comes out right needs no entry.
var saidAs = map[string]string{
	"Adaeze": "Ahda-ehzay", "Chioma": "Cheeohma", "Ifeoma": "Eefayohma", "Yetunde": "Yehtoonday", "Hadiza": "Hahdeeza", "Folasade": "Follashahday", "Adebayo": "Adebye-oh",
	"Amadou": "Ahmahdoo", "Chidi": "Cheedee", "Kwame": "Kwahmeh", "Nnamdi": "Nahmdee", "Olumide": "Ohloomeeday", "Ousmane": "Oosmahn", "Temitope": "Temmeetohpay",
	"Seun": "Shayoon", "Bongiwe": "Bong-gheeway", "Nomvula": "Nomvoola", "Thandiwe": "Tahndeeway", "Wangari": "Wahngahree", "Wanjiru": "Wahnjeeroo", "Zuri": "Zoo-ree",
	"Sipho": "Seepoh", "Thabo": "Tahboh", "Tekle": "Tekleh", "Otieno": "Ohtyenno", "Imani": "Imahnee", "Itumeleng": "Eetoomeleng", "Kagiso": "Kahheeso",
	"Aisha": "Eye-eesha", "Amina": "Ahmeena", "Dalia": "Dahleea", "Farida": "Fahreeda", "Fatima": "Fahtima", "Jamila": "Jameela", "Khadija": "Kahdeejah",
	"Mariam": "Mahriam", "Rania": "Rahnya", "Sadia": "Sahdeea", "Yasmin": "Yasmeen", "Zainab": "Zaynahb", "Hamid": "Hahmeed", "Ibrahim": "Ibraheem", "Idris": "Eedreess",
	"Karim": "Kareem", "Yusuf": "Yoosoof", "Murad": "Moorahd", "Amal": "Ahmahl", "Ihsan": "Eehsahn", "Sabah": "Sahbah", "Aylin": "Eyeleen", "Elif": "Eleef",
	"Emine": "Emmeeneh", "Gulnara": "Goolnahra", "Laleh": "Lahleh", "Nasrin": "Nasreen", "Shirin": "Sheereen", "Emre": "Emreh", "Kaveh": "Kahveh", "Rustam": "Roostam",
	"Umut": "Oomoot", "Derya": "Dehrya", "Kavita": "Kahveetah", "Priya": "Preeya", "Tahmina": "Tahmeena", "Ravi": "Rahvee", "Vikram": "Vickrum", "Kiran": "Kirrun",
	"Nikhil": "Nickill", "Rukmini": "Rookminee", "Lihua": "Leehwah", "Jiaying": "Jah-ying", "Xiulan": "Shoolahn", "Qiaolin": "Chowlin", "Weiming": "Wayming",
	"Haoran": "Howrahn", "Zhiqiang": "Jirchahng", "Jianyu": "Jennyoo", "Guowei": "Gwohway", "Shan": "Shahn", "Wen": "Wun", "Yun": "Yuen", "Zhen": "Jun", "Aiko": "Eyeko",
	"Naoko": "Nahohko", "Hiroshi": "Heeroshee", "Jiro": "Jeeroh", "Takumi": "Tahkoomee", "Hikaru": "Heekahroo", "Nao": "Nah-oh", "Eun-ji": "Unjee", "Seo-yeon": "Suh-yun",
	"Ha-eun": "Hah-un", "Min-jun": "Minjoon", "Ji-woo": "Jeewoo", "Haneul": "Hahnool", "Tuyet": "Twee-et", "Huong": "Huh-ong", "Thuy": "Twee", "Quang": "Kwahng",
	"Tuan": "Twahn", "Malee": "Mahlee", "Kanya": "Kahnya", "Niran": "Neerahn", "Anan": "Ahnahn", "Sophea": "Sohpeea", "Sopheap": "Sohpeeup", "Dewi": "Daywee",
	"Putri": "Pootree", "Ligaya": "Leegahya", "Nurul": "Noorool", "Budi": "Boodee", "Agus": "Ahgoos", "Bayu": "Buyoo", "Dian": "Deeahn", "Anahera": "Ahnahehra",
	"Hinemoa": "Heenehmoah", "Aroha": "Ahroha", "Malia": "Mahleeah", "Mahina": "Mahheena", "Wiremu": "Weerehmoo", "Keoni": "Kayohnee", "Sione": "See-ohneh",
	"Manu": "Mahnoo", "Alejandra": "Allehahndra", "Beatriz": "Bayahtreess", "Joana": "Zhooahna", "Leticia": "Leteesya", "Lucia": "Looseea", "Soledad": "Sohledahd",
	"Xiomara": "Seeohmahra", "Ximena": "Heemayna", "Noemi": "No-emmy", "Maite": "Mytay", "Tiago": "Teeahgo", "Guadalupe": "Gwahdaloopay", "Itzel": "Eetzel",
	"Nayeli": "Nah-yellee", "Amaru": "Ahmahroo", "Inti": "Intee", "Amari": "Ahmahree", "Shanice": "Shaneece", "Jelena": "Yelena", "Katarzyna": "Katazhinna",
	"Magdalena": "Magdalayna", "Milena": "Meelayna", "Danuta": "Dahnoota", "Ivan": "Eevahn", "Pavel": "Pahvel", "Sasha": "Sahsha", "Vanja": "Vahnya", "Andrei": "Ahndray",
	"Daiva": "Dyevah", "Kalina": "Kahleena", "Davit": "Dahveet", "Anneke": "Annika", "Signe": "Seegneh", "Solveig": "Sohlvay", "Ilse": "Ilseh", "Sunniva": "Soonneeva",
	"Mikael": "Meekahel", "Joost": "Yohst", "Eike": "Eyekuh", "Maren": "Mahren", "Chiara": "Keeahra", "Odile": "Ohdeel", "Ioana": "Yo-ahnah", "Giorgio": "Jorjoh",
	"Niamh": "Neev", "Ayelet": "Ah-yellet", "Tamar": "Tahmahr", "Yael": "Yah-ell", "Boaz": "Boh-azz",
}

// soundsLike says whether speech recognition may have written heard for this first name.
func soundsLike(heard, first string) bool {
	h := joined(heard)
	if h == "" {
		return false
	}
	return slices.Contains(strings.Fields(heardAs[first]), h) || soundOf(h) == soundOf(first)
}

// Voiced writes a line for an English voice: the first names in it are spelled as they sound. The subtitles keep the name
// as it is written.
func Voiced(line string) string {
	var b strings.Builder
	for len(line) > 0 {
		end := strings.IndexFunc(line, func(r rune) bool { return !isWord(r) && r != '-' })
		if end < 0 {
			end = len(line)
		}
		if to, ok := saidAs[line[:end]]; ok {
			b.WriteString(to)
		} else {
			b.WriteString(line[:end])
		}
		rest := line[end:]
		next := strings.IndexFunc(rest, isWord)
		if next < 0 {
			next = len(rest)
		}
		b.WriteString(rest[:next])
		line = rest[next:]
	}
	return b.String()
}
