// MacSourcePorts: libc++ has std::from_chars for float and double only on macOS 26+, and
// std::to_chars for them only on 13.3+; OpenBlood2 uses both. The build script renames the game's
// std::from_chars/std::to_chars calls to msp:: ones and force-includes this header: integers go to
// the std:: functions as before, floating point uses strtod_l/snprintf_l in the C locale, following
// the charconv rules (no leading whitespace or '+', hex without a 0x prefix).
#pragma once
#if defined(__cplusplus) && __cplusplus >= 201703L
#include <algorithm>
#include <cerrno>
#include <charconv>
#include <cstdlib>
#include <string>
#include <system_error>
#include <type_traits>
#include <xlocale.h>

namespace msp
{
    template <class T>
    std::from_chars_result from_chars_floating(const char* first, const char* last, T& value,
                                               std::chars_format format)
    {
        if (first == last || *first == '+' || *first == ' ' || (*first >= '\t' && *first <= '\r'))
            return {first, std::errc::invalid_argument};
        const bool negative = *first == '-';
        // strtod needs a terminated string; from_chars input is a range.
        std::string text(first, last);
        const bool hex = format == std::chars_format::hex;
        if (hex)
        {
            const std::size_t at = negative ? 1 : 0;
            // from_chars' hex format takes no prefix: "0x1p3" stops after the 0.
            if (text.size() > at + 1 && text[at] == '0' && (text[at + 1] == 'x' || text[at + 1] == 'X'))
                text.resize(at + 1);
            text.insert(at, "0x");
        }
        else if (format == std::chars_format::fixed)
        {
            // No exponent in fixed format: stop at it.
            const auto e = text.find_first_of("eE");
            if (e != std::string::npos)
                text.resize(e);
        }
        static locale_t c_locale = newlocale(LC_ALL_MASK, "C", nullptr);
        char* end = nullptr;
        errno = 0;
        T parsed;
        if constexpr (std::is_same_v<T, float>)
            parsed = strtof_l(text.c_str(), &end, c_locale);
        else if constexpr (std::is_same_v<T, double>)
            parsed = strtod_l(text.c_str(), &end, c_locale);
        else
            parsed = strtold_l(text.c_str(), &end, c_locale);
        std::size_t used = std::size_t(end - text.c_str());
        if (hex && used > 0)
            used = used >= 2 + (negative ? 1 : 0) ? used - 2 : 0;
        if (used == 0)
            return {first, std::errc::invalid_argument};
        if (errno == ERANGE)
            return {first + used, std::errc::result_out_of_range};
        value = parsed;
        return {first + used, std::errc{}};
    }

    template <class T, class... Rest>
    std::from_chars_result from_chars(const char* first, const char* last, T& value, Rest... rest)
    {
        if constexpr (std::is_floating_point_v<T>)
            return from_chars_floating(first, last, value, std::chars_format(rest...));
        else
            return std::from_chars(first, last, value, rest...);
    }

    template <class T>
    std::from_chars_result from_chars(const char* first, const char* last, T& value)
    {
        if constexpr (std::is_floating_point_v<T>)
            return from_chars_floating(first, last, value, std::chars_format::general);
        else
            return std::from_chars(first, last, value);
    }
    // std::to_chars for floating point needs macOS 13.3: snprintf_l in the C locale. Without a
    // precision, the shortest text that reads back to the same value, as std::to_chars gives.
    template <class T>
    std::to_chars_result to_chars_floating(char* first, char* last, T value, std::chars_format format,
                                           int precision)
    {
        static locale_t c_locale = newlocale(LC_ALL_MASK, "C", nullptr);
        const char* spec = format == std::chars_format::fixed        ? "%.*Lf"
                           : format == std::chars_format::scientific ? "%.*Le"
                           : format == std::chars_format::hex        ? "%.*La"
                                                                     : "%.*Lg";
        char text[512];
        int length = 0;
        if (precision >= 0)
            length = snprintf_l(text, sizeof text, c_locale, spec, precision, (long double)value);
        else
            for (int digits = format == std::chars_format::fixed ? 0 : 1; digits <= 40; ++digits)
            {
                length = snprintf_l(text, sizeof text, c_locale, spec, digits, (long double)value);
                T back{};
                if (length > 0 && std::size_t(length) < sizeof text &&
                    from_chars_floating(text, text + length, back,
                                        format == std::chars_format::hex ? std::chars_format::general : format)
                            .ec == std::errc{} &&
                    back == value)
                    break;
            }
        // printf's hex has a 0x prefix that to_chars leaves out.
        const char* begin = text;
        std::string unprefixed;
        if (format == std::chars_format::hex && length > 0)
        {
            unprefixed.assign(text, std::size_t(length));
            const std::size_t at = unprefixed[0] == '-' ? 1 : 0;
            if (unprefixed.compare(at, 2, "0x") == 0)
                unprefixed.erase(at, 2);
            begin = unprefixed.c_str();
            length = int(unprefixed.size());
        }
        if (length < 0 || std::size_t(length) >= sizeof text || length > last - first)
            return {last, std::errc::value_too_large};
        std::copy(begin, begin + length, first);
        return {first + length, std::errc{}};
    }

    template <class T, class... Rest>
    std::to_chars_result to_chars(char* first, char* last, T value, Rest... rest)
    {
        if constexpr (std::is_floating_point_v<T>)
        {
            if constexpr (sizeof...(Rest) == 0)
                return to_chars_floating(first, last, value, std::chars_format::general, -1);
            else if constexpr (sizeof...(Rest) == 1)
                return to_chars_floating(first, last, value, rest..., -1);
            else
                return to_chars_floating(first, last, value, rest...);
        }
        else
            return std::to_chars(first, last, value, rest...);
    }
} // namespace msp
#endif
