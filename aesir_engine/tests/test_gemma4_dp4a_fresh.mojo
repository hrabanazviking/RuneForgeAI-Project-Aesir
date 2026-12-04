"""Fresh-session generation via the production next_chunk path, dp4a spec arg."""
from std.sys import argv
from core.gemma4_cuda import Gemma4CUDASession
from core.dp4a_config import dp4a_config_from_spec
from core.sampling_config import NativeSamplingConfig

def read_file(path: String) raises -> String:
    with open(path, "r") as f:
        return f.read()

def main() raises:
    var args = argv()
    var cfg = dp4a_config_from_spec(args[2])
    var session = Gemma4CUDASession(args[1], 8192, prefill_batch=8, prefix_cache=False, dp4a=cfg)
    session.configure_sampling(NativeSamplingConfig())
    session.configure_control(1200000)
    session.begin_turn(read_file(args[3]), read_file(args[4]), 80)
    var toks = List[Int]()
    toks.append(session.pending_token)
    while session.generating and len(toks) < 16:
        _ = session.next_chunk()
        toks.append(session.pending_token)
    for i in range(len(toks)):
        print("TOK", i, toks[i])
