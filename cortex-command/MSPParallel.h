#pragma once

// Used on macOS in place of the C++17 parallel std::for_each, which Apple's C++
// library doesn't have. Runs on libdispatch. The build script swaps the calls.

#include <algorithm>
#include <cstddef>
#include <iterator>

#include <dispatch/dispatch.h>

namespace RTE {
	template <class RandomIt, class Function>
	void ParallelForEach(RandomIt first, RandomIt last, Function function) {
		const std::size_t count = static_cast<std::size_t>(std::distance(first, last));
		if (count == 0) {
			return;
		}
		// Hand the items out in at most 64 runs, since many callers do very little per item.
		const std::size_t runs = std::min<std::size_t>(count, 64);
		auto body = [&](std::size_t run) {
			const std::size_t end = count * (run + 1) / runs;
			for (std::size_t i = count * run / runs; i < end; ++i) {
				function(first[static_cast<std::ptrdiff_t>(i)]);
			}
		};
		using Body = decltype(body);
		dispatch_apply_f(runs, DISPATCH_APPLY_AUTO, &body, [](void* context, std::size_t run) { (*static_cast<Body*>(context))(run); });
	}
} // namespace RTE
