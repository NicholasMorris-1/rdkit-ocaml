(*ADT for al ightweight description of a molecule, with just name and smiles string*)
type molecules_descriptions = {
  name : string;
  description : string;
}

(*This data struscture resembles the molecule graph structure found in RDKit, which can be populated by parsing the JSONs*)

type atom = {
  id : int;
  atomic_num : int;
  formal_charge : int;
  aromatic : bool;
  hydrogens : int;
}

type bond_type =
  | Single
  | Double
  | Triple
  | Aromatic

type bond = {
  id : int;
  a1 : int;  (* atom index *)
  a2 : int;
  bond_type : bond_type;
}

type conformer = {
  coords : (float * float * float) array;
}

type mol = {
  atoms : atom array;
  bonds : bond array;

  (* adjacency list for fast traversal *)
  adj : int list array;

  conformers : conformer list;
}
