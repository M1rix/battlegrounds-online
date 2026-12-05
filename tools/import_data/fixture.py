"""Original synthetic test pack; no original assets or data."""
import argparse
from pathlib import Path
from .pipeline import write_pack

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--out",type=Path,required=True)
    args=p.parse_args()
    write_pack(args.out,{"maps":[{"id":900001,"name":"Synthetic test map"}],
                         "spells":[{"id":900002,"name":"Synthetic test spell","executable":False}],
                         "items":[]},{"fixture":True},"client")
    print("M01_FIXTURE_WRITTEN")
if __name__=="__main__":
    main()
