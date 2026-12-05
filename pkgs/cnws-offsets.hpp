// Opt-in cnws protocol: one bounded UTF-8 line per request, one line of
// cumulative byte offsets (including 0 and end) per reply. Never echo text.
namespace offsets_v1 {
constexpr size_t max_bytes = 4096;

bool valid_utf8(const std::string& text) {
  for (size_t i = 0; i < text.size();) {
    unsigned c = static_cast<unsigned char>(text[i++]);
    if (c < 0x80) {
      if (c < 0x20 || c == 0x7f) return false;
      continue;
    }
    unsigned n = c >= 0xc2 && c <= 0xdf ? 1 : c >= 0xe0 && c <= 0xef ? 2 :
                 c >= 0xf0 && c <= 0xf4 ? 3 : 0;
    if (n == 0 || n > text.size() - i) return false;
    unsigned first = static_cast<unsigned char>(text[i]);
    if ((c == 0xe0 && first < 0xa0) || (c == 0xed && first >= 0xa0) ||
        (c == 0xf0 && first < 0x90) || (c == 0xf4 && first >= 0x90)) return false;
    while (n--) {
      if ((static_cast<unsigned char>(text[i++]) & 0xc0) != 0x80) return false;
    }
  }
  return true;
}

int run(const cppjieba::Jieba& jieba) {
  std::cout << "cnws-offsets-v1" << std::endl;
  std::string input;
  std::vector<std::string> words;
  std::vector<size_t> offsets;
  for (int ch; (ch = std::cin.get()) != EOF;) {
    if (ch != '\n') {
      if (input.size() == max_bytes) return EXIT_FAILURE;
      input.push_back(static_cast<char>(ch));
      continue;
    }
    if (input.empty() || !valid_utf8(input)) return EXIT_FAILURE;
    words.clear();
    offsets.clear();
    size_t pos = 0;
    jieba.Cut(input, words, true);
    for (const auto& word : words) {
      if (word.empty() || input.compare(pos, word.size(), word) != 0) return EXIT_FAILURE;
      pos += word.size();
      if (pos < input.size() && (static_cast<unsigned char>(input[pos]) & 0xc0) == 0x80)
        return EXIT_FAILURE;
      offsets.push_back(pos);
    }
    if (pos != input.size()) return EXIT_FAILURE;
    std::cout << '0';
    for (size_t offset : offsets) std::cout << ' ' << offset;
    std::cout << std::endl;
    if (!std::cout) return EXIT_FAILURE;
    input.clear();
  }
  return input.empty() && std::cin.eof() ? EXIT_SUCCESS : EXIT_FAILURE;
}
}  // namespace offsets_v1
