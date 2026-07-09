open Graph

type hydbridization = SP | SP2 | SP3
type aromaticity = Aromatic | NonAromatic

type atom = {
    atomic_number: int;
    formal_charge: int;
    isotope: int option;
    hybridization: hydbridization;
    aromaticity: aromaticity;
    index: int;
  }

module Atom = struct
  type t = atom

  let compare = compare
  let hash = Hashtbl.hash
  let equal = (=)
end

type bond_type = Single | Double | Triple | Aromatic
type bond_dir = None | BeginWedge | BeginDash
type stereo = None | StereoOz | StereoOE



type bond = {
    id: int;
    atom1: Atom.t;
    atom2: Atom.t;
    bond_type: bond_type;
    bond_dir: bond_dir;
    stereo: stereo;
    conjugated: bool;
  }

module MoleculeGraph = Graph.Imperative.Graph.Concrete(Atom)
