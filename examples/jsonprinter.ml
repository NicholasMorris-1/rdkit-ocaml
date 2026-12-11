open Rdkit_ocaml
open Rdkit_ocaml.ROMol
open Helper


let test_smiles = "c1ccc2c(c1)CCC2"

let test_json = get_json_from_smiles test_smiles

let pretty_print_json json_str =
  let json = Yojson.Safe.from_string json_str in
  Yojson.Safe.pretty_to_string json

let pretty_json = pretty_print_json test_json

let () = print_endline pretty_json

let test_graph = get_ocaml_molecule_graph_from_smiles test_smiles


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
