open Graph

(* ---------- Atom types ---------- *)

type hybridization =
  | SP
  | SP2
  | SP3

type aromaticity =
  | Aromatic
  | NonAromatic

type atom = {
  atomic_number : int;
  formal_charge : int;
  isotope : int option;
  hybridization : hybridization;
  aromaticity : aromaticity;
  index : int;
}

module Atom = struct
  type t = atom

  let compare = compare
  let hash = Hashtbl.hash
  let equal = (=)
end

(* ---------- Bond types ---------- *)

type bond_type =
  | Single
  | Double
  | Triple
  | AromaticBond

type bond_dir =
  | NoDirection
  | BeginWedge
  | BeginDash

type stereo =
  | NoStereo
  | StereoOz
  | StereoOE

type bond = {
  bond_type : bond_type;
  bond_dir : bond_dir;
  stereo : stereo;
  conjugated : bool;
}

module Bond = struct
  type t = bond

  let compare = compare

  let default =
    {
      bond_type = Single;
      bond_dir = NoDirection;
      stereo = NoStereo;
      conjugated = false;
    }
end

(* ---------- Graph ---------- *)

module MoleculeGraph =
  Graph.Imperative.Digraph.ConcreteBidirectionalLabeled
    (Atom)
    (Bond)

(* ---------- Graphviz ---------- *)

module Dot = Graph.Graphviz.Dot(struct
  include MoleculeGraph

  let edge_attributes e =
    let label =
      match E.label e with
      | { bond_type = Single; _ } -> "1"
      | { bond_type = Double; _ } -> "2"
      | { bond_type = Triple; _ } -> "3"
      | { bond_type = AromaticBond; _ } -> "A"
    in
    [`Label label]

  let default_edge_attributes _ = []

  let get_subgraph _ = None

  let vertex_name v =
    string_of_int v.index

  let vertex_attributes v =
    let label =
      Printf.sprintf "%d\n%d"
        v.atomic_number
        v.index
    in
    [`Label label]

  let default_vertex_attributes _ = []

  let graph_attributes _ = []
end)

(* ---------- Example ---------- *)

let () =
  let g = MoleculeGraph.create () in

  let c1 =
    {
      atomic_number = 6;
      formal_charge = 0;
      isotope = None;
      hybridization = SP2;
      aromaticity = Aromatic;
      index = 0;
    }
  in

  let c2 =
    {
      atomic_number = 6;
      formal_charge = 0;
      isotope = None;
      hybridization = SP2;
      aromaticity = Aromatic;
      index = 1;
    }
  in

  MoleculeGraph.add_vertex g c1;
  MoleculeGraph.add_vertex g c2;

  MoleculeGraph.add_edge_e g
    (MoleculeGraph.E.create
       c1
       {
         bond_type = Double;
         bond_dir = NoDirection;
         stereo = NoStereo;
         conjugated = true;
       }
       c2);

  let oc = open_out "molecule.dot" in
  Dot.output_graph oc g;
  close_out oc
