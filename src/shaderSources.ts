import village from '../shaders/village.glsl?raw';
import harbour from '../shaders/harbour.glsl?raw';
import saga from '../shaders/saga.glsl?raw';
import lake from '../shaders/lake.glsl?raw';
import beach from '../shaders/beach.glsl?raw';
import volcano from '../shaders/volcano.glsl?raw';
import temple from '../shaders/temple.glsl?raw';
import oasis from '../shaders/oasis.glsl?raw';
import railway from '../shaders/railway.glsl?raw';
import mars from '../shaders/mars.glsl?raw';
import reef from '../shaders/reef.glsl?raw';
import undergrowth from '../shaders/undergrowth.glsl?raw';
import maya from '../shaders/maya.glsl?raw';
import city from '../shaders/city.glsl?raw';
import cemetery from '../shaders/cemetery.glsl?raw';
import dinosaurs from '../shaders/dinosaurs.glsl?raw';
import christmas from '../shaders/christmas.glsl?raw';
import pirates from '../shaders/pirates.glsl?raw';
import west from '../shaders/west.glsl?raw';
import arctic from '../shaders/arctic.glsl?raw';
import egypt from '../shaders/egypt.glsl?raw';
import islands from '../shaders/islands.glsl?raw';
import station from '../shaders/station.glsl?raw';
import venice from '../shaders/venice.glsl?raw';
import park from '../shaders/park.glsl?raw';
import resolve from './shaders/resolve.glsl?raw';
import sky from './shaders/sky.glsl?raw';
import half from './shaders/half.glsl?raw';
import lens from './shaders/lens.glsl?raw';
import down from './shaders/down.glsl?raw';
import up from './shaders/up.glsl?raw';
import develop from './shaders/develop.glsl?raw';
import post from './shaders/post.glsl?raw';
import outline from './shaders/outline.glsl?raw';

export const SCENE_SOURCES: Record<string, string> = {
  village,
  harbour,
  saga,
  lake,
  beach,
  volcano,
  temple,
  oasis,
  railway,
  mars,
  reef,
  undergrowth,
  maya,
  city,
  cemetery,
  dinosaurs,
  christmas,
  pirates,
  west,
  arctic,
  egypt,
  islands,
  station,
  venice,
  park,
};

export const CHAIN_SOURCES: Record<string, string> = {
  resolve,
  sky,
  half,
  lens,
  down,
  up,
  develop,
  post,
  outline,
};
